// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {ERC2981} from "@openzeppelin/contracts/token/common/ERC2981.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {EIP712} from "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";

/// @title SignatureMintERC721
/// @notice Abstract base for ArcNova passes: free, whitelist-gated (EIP712 signature) ERC721 mint.
/// @dev Transfers are NOT restricted — standard ERC721 behaviour so external marketplaces work.
///      `pause()` only blocks minting; it does not affect transfers or approvals.
abstract contract SignatureMintERC721 is
    ERC721,
    ERC2981,
    Ownable2Step,
    Pausable,
    ReentrancyGuard,
    EIP712
{
    /// @dev EIP712 typehash for a mint authorization signed by the backend signer.
    bytes32 public constant MINT_AUTHORIZATION_TYPEHASH =
        keccak256(
            "MintAuthorization(address buyer,uint256 quantity,uint256 maxQuantity,uint256 deadline,uint256 nonce)"
        );

    /// @notice Hard cap on total supply, set at deployment.
    uint256 public immutable MAX_SUPPLY;

    /// @notice Number of tokens minted so far.
    uint256 public totalMinted;

    /// @notice Backend authorized signer for mint authorizations.
    address public signerAddress;

    /// @dev Next token id to mint (starts at 1).
    uint256 private _nextTokenId = 1;

    /// @dev Base URI for token metadata.
    string private _baseTokenURI;

    /// @notice Cumulative amount minted per buyer (enforces per-wallet `maxQuantity`).
    mapping(address => uint256) public mintedOf;

    /// @notice Tracks used (buyer, nonce) pairs to prevent signature replay.
    mapping(address => mapping(uint256 => bool)) public usedNonces;

    event SignerAddressUpdated(address indexed previousSigner, address indexed newSigner);
    event BaseURIUpdated(string newBaseURI);
    event Minted(address indexed buyer, uint256 quantity, uint256 nonce);

    error MaxSupplyZero();
    error ZeroSigner();
    error RoyaltyTooHigh();
    error SignatureExpired();
    error InvalidQuantity();
    error NonceAlreadyUsed();
    error InvalidSignature();
    error ExceedsMaxQuantity();
    error ExceedsMaxSupply();

    constructor(
        string memory name_,
        string memory symbol_,
        string memory eip712Name_,
        uint256 maxSupply_,
        address signerAddress_,
        address royaltyReceiver_,
        uint96 royaltyFeeNumerator_,
        string memory baseURI_,
        address initialOwner_
    ) ERC721(name_, symbol_) EIP712(eip712Name_, "1") Ownable(initialOwner_) {
        if (maxSupply_ == 0) revert MaxSupplyZero();
        if (signerAddress_ == address(0)) revert ZeroSigner();
        if (royaltyFeeNumerator_ > 1000) revert RoyaltyTooHigh();

        MAX_SUPPLY = maxSupply_;
        signerAddress = signerAddress_;
        _baseTokenURI = baseURI_;
        _setDefaultRoyalty(royaltyReceiver_, royaltyFeeNumerator_);
    }

    /// @notice Mint `quantity` tokens using a backend-signed authorization.
    /// @dev Free mint — no on-chain payment. Whitelist gate is the signature itself.
    function mintWithSignature(
        uint256 quantity,
        uint256 maxQuantity,
        uint256 deadline,
        uint256 nonce,
        bytes calldata signature
    ) external nonReentrant whenNotPaused {
        if (block.timestamp > deadline) revert SignatureExpired();
        if (quantity == 0) revert InvalidQuantity();
        if (usedNonces[msg.sender][nonce]) revert NonceAlreadyUsed();

        bytes32 structHash = keccak256(
            abi.encode(
                MINT_AUTHORIZATION_TYPEHASH,
                msg.sender,
                quantity,
                maxQuantity,
                deadline,
                nonce
            )
        );
        address recovered = ECDSA.recover(_hashTypedDataV4(structHash), signature);
        if (recovered != signerAddress) revert InvalidSignature();

        if (mintedOf[msg.sender] + quantity > maxQuantity) revert ExceedsMaxQuantity();
        if (totalMinted + quantity > MAX_SUPPLY) revert ExceedsMaxSupply();

        usedNonces[msg.sender][nonce] = true;
        mintedOf[msg.sender] += quantity;
        totalMinted += quantity;

        uint256 tokenId = _nextTokenId;
        for (uint256 i = 0; i < quantity; ) {
            _safeMint(msg.sender, tokenId);
            unchecked {
                ++tokenId;
                ++i;
            }
        }
        _nextTokenId = tokenId;

        emit Minted(msg.sender, quantity, nonce);
    }

    // --- Owner controls ---

    function setSignerAddress(address newSigner) external onlyOwner {
        if (newSigner == address(0)) revert ZeroSigner();
        emit SignerAddressUpdated(signerAddress, newSigner);
        signerAddress = newSigner;
    }

    function setBaseURI(string calldata newBaseURI) external onlyOwner {
        _baseTokenURI = newBaseURI;
        emit BaseURIUpdated(newBaseURI);
    }

    function setDefaultRoyalty(address receiver, uint96 feeNumerator) external onlyOwner {
        if (feeNumerator > 1000) revert RoyaltyTooHigh();
        _setDefaultRoyalty(receiver, feeNumerator);
    }

    /// @notice Pause minting. Does NOT pause transfers/approvals.
    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    // --- Views / overrides ---

    function _baseURI() internal view override returns (string memory) {
        return _baseTokenURI;
    }

    function supportsInterface(bytes4 interfaceId)
        public
        view
        override(ERC721, ERC2981)
        returns (bool)
    {
        return super.supportsInterface(interfaceId);
    }
}
