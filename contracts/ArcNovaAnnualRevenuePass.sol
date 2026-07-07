// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {SignatureMintERC721} from "./SignatureMintERC721.sol";

/// @title ArcNovaAnnualRevenuePass
/// @notice Freely-transferable ERC721 representing an annual revenue entitlement.
/// @dev Annual revenue attribution is decided off-chain by a yearly holder snapshot
///      (see RevenueRegistry). This contract only handles the asset layer.
contract ArcNovaAnnualRevenuePass is SignatureMintERC721 {
    constructor(
        string memory name_,
        string memory symbol_,
        uint256 maxSupply_,
        address signerAddress_,
        address royaltyReceiver_,
        uint96 royaltyFeeNumerator_,
        string memory baseURI_,
        address initialOwner_
    )
        SignatureMintERC721(
            name_,
            symbol_,
            "ArcNovaAnnualRevenuePass",
            maxSupply_,
            signerAddress_,
            royaltyReceiver_,
            royaltyFeeNumerator_,
            baseURI_,
            initialOwner_
        )
    {}
}
