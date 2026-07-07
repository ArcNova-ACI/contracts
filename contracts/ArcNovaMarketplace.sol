// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {EIP712} from "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import {IERC165} from "@openzeppelin/contracts/utils/introspection/IERC165.sol";
import {IERC2981} from "@openzeppelin/contracts/interfaces/IERC2981.sol";

/// @title ArcNovaMarketplace
/// @notice Fixed-price ERC721 marketplace using off-chain EIP712 signed listings (gasless listing).
///         Sellers sign a Listing; buyers fulfill on-chain. Honors ERC2981 royalties and a
///         configurable platform fee. Works with any ERC721.
contract ArcNovaMarketplace is Ownable2Step, Pausable, ReentrancyGuard, EIP712 {
    using SafeERC20 for IERC20;

    struct Listing {
        address seller;
        address nftContract;
        uint256 tokenId;
        address paymentToken; // address(0) == native coin (ETH/BNB)
        uint256 price;
        uint256 expiry;
        uint256 nonce;
    }

    bytes32 public constant LISTING_TYPEHASH =
        keccak256(
            "Listing(address seller,address nftContract,uint256 tokenId,address paymentToken,uint256 price,uint256 expiry,uint256 nonce)"
        );

    uint96 public constant MAX_FEE_BPS = 1000; // 10%

    /// @notice Platform fee in basis points, sent to `treasury`.
    uint96 public feeBps;

    /// @notice Platform fee recipient.
    address public treasury;

    /// @notice Whitelist of ERC20 payment tokens.
    mapping(address => bool) public allowedPaymentTokens;

    /// @notice Whether native-coin payment is enabled.
    bool public nativePaymentEnabled;

    /// @notice Orders that have been filled or cancelled, keyed by order hash.
    mapping(bytes32 => bool) public cancelledOrFilled;

    event ListingFilled(
        bytes32 indexed orderHash,
        address indexed seller,
        address indexed buyer,
        address nftContract,
        uint256 tokenId,
        address paymentToken,
        uint256 price
    );
    event ListingCancelled(bytes32 indexed orderHash, address indexed seller);
    event FeeBpsUpdated(uint96 newFeeBps);
    event TreasuryUpdated(address indexed newTreasury);
    event PaymentTokenUpdated(address indexed token, bool allowed);
    event NativePaymentUpdated(bool enabled);

    error FeeTooHigh();
    error ZeroTreasury();
    error ListingExpired();
    error ListingInactive();
    error InvalidSignature();
    error PaymentTokenNotAllowed();
    error IncorrectPayment();
    error InvalidRoyalty();
    error NotSeller();
    error NativeTransferFailed();

    constructor(
        address treasury_,
        uint96 feeBps_,
        address initialOwner_
    ) EIP712("ArcNovaMarketplace", "1") Ownable(initialOwner_) {
        if (treasury_ == address(0)) revert ZeroTreasury();
        if (feeBps_ > MAX_FEE_BPS) revert FeeTooHigh();
        treasury = treasury_;
        feeBps = feeBps_;
    }

    /// @notice Fulfill a seller-signed fixed-price listing.
    /// @dev Buyer is `msg.sender`. For native payment, send exactly `order.price` as msg.value.
    ///      Seller must have approved this contract for the NFT.
    function fulfillListing(Listing calldata order, bytes calldata signature)
        external
        payable
        nonReentrant
        whenNotPaused
    {
        if (block.timestamp > order.expiry) revert ListingExpired();

        bytes32 orderHash = _hashListing(order);
        if (cancelledOrFilled[orderHash]) revert ListingInactive();

        address recovered = ECDSA.recover(_hashTypedDataV4(orderHash), signature);
        if (recovered != order.seller) revert InvalidSignature();

        _validatePayment(order);

        // Effects: mark filled before any external interaction.
        cancelledOrFilled[orderHash] = true;

        // Split price: royalty -> platform fee -> seller remainder.
        (address royaltyReceiver, uint256 royaltyAmount) =
            _royaltyInfo(order.nftContract, order.tokenId, order.price);
        uint256 feeAmount = (order.price * feeBps) / 10000;

        uint256 deductions = royaltyAmount + feeAmount;
        if (deductions > order.price) revert InvalidRoyalty();
        uint256 sellerAmount = order.price - deductions;

        if (order.paymentToken == address(0)) {
            _distributeNative(royaltyReceiver, royaltyAmount, feeAmount, order.seller, sellerAmount);
        } else {
            _distributeERC20(
                order.paymentToken,
                royaltyReceiver,
                royaltyAmount,
                feeAmount,
                order.seller,
                sellerAmount
            );
        }

        IERC721(order.nftContract).safeTransferFrom(order.seller, msg.sender, order.tokenId);

        emit ListingFilled(
            orderHash,
            order.seller,
            msg.sender,
            order.nftContract,
            order.tokenId,
            order.paymentToken,
            order.price
        );
    }

    /// @notice Cancel a listing on-chain so it can no longer be filled. Seller only.
    function cancelListing(Listing calldata order) external {
        if (msg.sender != order.seller) revert NotSeller();
        bytes32 orderHash = _hashListing(order);
        if (cancelledOrFilled[orderHash]) revert ListingInactive();
        cancelledOrFilled[orderHash] = true;
        emit ListingCancelled(orderHash, order.seller);
    }

    // --- Internal helpers ---

    function _validatePayment(Listing calldata order) private view {
        if (order.paymentToken == address(0)) {
            if (!nativePaymentEnabled) revert PaymentTokenNotAllowed();
            if (msg.value != order.price) revert IncorrectPayment();
        } else {
            if (!allowedPaymentTokens[order.paymentToken]) revert PaymentTokenNotAllowed();
            if (msg.value != 0) revert IncorrectPayment();
        }
    }

    function _distributeERC20(
        address token,
        address royaltyReceiver,
        uint256 royaltyAmount,
        uint256 feeAmount,
        address seller,
        uint256 sellerAmount
    ) private {
        IERC20 erc20 = IERC20(token);
        if (royaltyAmount > 0 && royaltyReceiver != address(0)) {
            erc20.safeTransferFrom(msg.sender, royaltyReceiver, royaltyAmount);
        }
        if (feeAmount > 0) {
            erc20.safeTransferFrom(msg.sender, treasury, feeAmount);
        }
        if (sellerAmount > 0) {
            erc20.safeTransferFrom(msg.sender, seller, sellerAmount);
        }
    }

    function _distributeNative(
        address royaltyReceiver,
        uint256 royaltyAmount,
        uint256 feeAmount,
        address seller,
        uint256 sellerAmount
    ) private {
        if (royaltyAmount > 0 && royaltyReceiver != address(0)) {
            _sendNative(royaltyReceiver, royaltyAmount);
        }
        if (feeAmount > 0) {
            _sendNative(treasury, feeAmount);
        }
        if (sellerAmount > 0) {
            _sendNative(seller, sellerAmount);
        }
    }

    function _sendNative(address to, uint256 amount) private {
        (bool ok, ) = to.call{value: amount}("");
        if (!ok) revert NativeTransferFailed();
    }

    function _royaltyInfo(address nft, uint256 tokenId, uint256 price)
        private
        view
        returns (address receiver, uint256 amount)
    {
        try IERC165(nft).supportsInterface(type(IERC2981).interfaceId) returns (bool ok) {
            if (ok) {
                try IERC2981(nft).royaltyInfo(tokenId, price) returns (
                    address r,
                    uint256 a
                ) {
                    return (r, a);
                } catch {}
            }
        } catch {}
        return (address(0), 0);
    }

    function _hashListing(Listing calldata order) private pure returns (bytes32) {
        return
            keccak256(
                abi.encode(
                    LISTING_TYPEHASH,
                    order.seller,
                    order.nftContract,
                    order.tokenId,
                    order.paymentToken,
                    order.price,
                    order.expiry,
                    order.nonce
                )
            );
    }

    // --- Owner controls ---

    function setFeeBps(uint96 newFeeBps) external onlyOwner {
        if (newFeeBps > MAX_FEE_BPS) revert FeeTooHigh();
        feeBps = newFeeBps;
        emit FeeBpsUpdated(newFeeBps);
    }

    function setTreasury(address newTreasury) external onlyOwner {
        if (newTreasury == address(0)) revert ZeroTreasury();
        treasury = newTreasury;
        emit TreasuryUpdated(newTreasury);
    }

    function setAllowedPaymentToken(address token, bool allowed) external onlyOwner {
        allowedPaymentTokens[token] = allowed;
        emit PaymentTokenUpdated(token, allowed);
    }

    function setNativePaymentEnabled(bool enabled) external onlyOwner {
        nativePaymentEnabled = enabled;
        emit NativePaymentUpdated(enabled);
    }

    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    /// @notice Compute the EIP712 order hash for a listing (for off-chain tooling/tests).
    function hashListing(Listing calldata order) external view returns (bytes32) {
        return _hashTypedDataV4(_hashListing(order));
    }
}
