// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";

/// @title ArcNovaRevenueRegistry
/// @notice On-chain record of annual revenue settlement reports. Pure bookkeeping:
///         it does not hold funds, calculate revenue, or distribute anything.
contract ArcNovaRevenueRegistry is Ownable2Step {
    struct AnnualSettlement {
        uint256 year;
        uint256 snapshotTime;
        uint256 totalNetRevenue;
        uint256 revenuePoolAmount;
        bytes32 holderSnapshotHash;
        bytes32 reportHash;
        string reportURI;
        uint256 publishedAt;
        bool exists;
    }

    /// @notice Settlement report per year.
    mapping(uint256 => AnnualSettlement) public settlements;

    event AnnualSettlementPublished(
        uint256 indexed year,
        uint256 snapshotTime,
        uint256 totalNetRevenue,
        uint256 revenuePoolAmount,
        bytes32 holderSnapshotHash,
        bytes32 reportHash,
        string reportURI,
        uint256 publishedAt
    );

    error InvalidYear();
    error InvalidSnapshotTime();
    error InvalidHolderSnapshotHash();
    error InvalidReportHash();
    error EmptyReportURI();
    error SettlementAlreadyExists();

    constructor(address initialOwner_) Ownable(initialOwner_) {}

    /// @notice Publish the immutable settlement record for a given year.
    function publishAnnualSettlement(
        uint256 year,
        uint256 snapshotTime,
        uint256 totalNetRevenue,
        uint256 revenuePoolAmount,
        bytes32 holderSnapshotHash,
        bytes32 reportHash,
        string calldata reportURI
    ) external onlyOwner {
        if (year == 0) revert InvalidYear();
        if (snapshotTime == 0) revert InvalidSnapshotTime();
        if (holderSnapshotHash == bytes32(0)) revert InvalidHolderSnapshotHash();
        if (reportHash == bytes32(0)) revert InvalidReportHash();
        if (bytes(reportURI).length == 0) revert EmptyReportURI();
        if (settlements[year].exists) revert SettlementAlreadyExists();

        settlements[year] = AnnualSettlement({
            year: year,
            snapshotTime: snapshotTime,
            totalNetRevenue: totalNetRevenue,
            revenuePoolAmount: revenuePoolAmount,
            holderSnapshotHash: holderSnapshotHash,
            reportHash: reportHash,
            reportURI: reportURI,
            publishedAt: block.timestamp,
            exists: true
        });

        emit AnnualSettlementPublished(
            year,
            snapshotTime,
            totalNetRevenue,
            revenuePoolAmount,
            holderSnapshotHash,
            reportHash,
            reportURI,
            block.timestamp
        );
    }
}
