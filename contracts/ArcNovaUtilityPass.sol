// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {SignatureMintERC721} from "./SignatureMintERC721.sol";

/// @title ArcNovaUtilityPass
/// @notice Freely-transferable ERC721 representing a utility entitlement.
/// @dev Entitlement binding/expiry is handled entirely off-chain by watching Transfer events.
contract ArcNovaUtilityPass is SignatureMintERC721 {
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
            "ArcNovaUtilityPass",
            maxSupply_,
            signerAddress_,
            royaltyReceiver_,
            royaltyFeeNumerator_,
            baseURI_,
            initialOwner_
        )
    {}
}
