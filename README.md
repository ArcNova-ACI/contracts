# ArcNova Contracts

Smart contracts for the ArcNova NFT ecosystem: two freely-transferable ERC721 passes,
an annual revenue settlement registry, and a fixed-price NFT marketplace. Built with Hardhat.

Contracts target **Solidity 0.8.24** and **OpenZeppelin Contracts 5.x**. Because OZ 5.4+ uses
the `mcopy` opcode, the project compiles with the **Cancun** EVM and `viaIR` enabled.

## Contracts

| Contract | Description |
| --- | --- |
| `SignatureMintERC721.sol` | Abstract base for the passes. Free, whitelist-gated mint via an EIP-712 signature from a backend signer. Enforces per-wallet `maxQuantity`, a global `MAX_SUPPLY`, and nonce-based replay protection. Includes ERC2981 royalties. `pause()` blocks **minting only** — transfers and approvals are never restricted. |
| `ArcNovaAnnualRevenuePass.sol` | Annual revenue entitlement pass. Extends `SignatureMintERC721`. Revenue attribution is decided off-chain by a yearly holder snapshot (see registry). |
| `ArcNovaUtilityPass.sol` | Utility entitlement pass. Extends `SignatureMintERC721`. Entitlement binding/expiry is handled off-chain by watching `Transfer` events. |
| `ArcNovaRevenueRegistry.sol` | On-chain record of annual settlement reports (`snapshotTime`, `holderSnapshotHash`, `reportHash`, `reportURI`, amounts). Pure bookkeeping — holds no funds and distributes nothing. One immutable record per year. |
| `ArcNovaMarketplace.sol` | Fixed-price marketplace using off-chain EIP-712 signed listings (gasless listing). Buyers fulfill on-chain. Supports any ERC721, stablecoin **and** native-coin payment, a configurable platform fee (max 10%), and honors ERC2981 royalties. |

## Design notes

- **Free, whitelist-gated mint.** Both passes are minted for free; the whitelist gate is the
  backend EIP-712 signature. No on-chain payment, KYC, or region logic lives in the contracts.
- **Freely transferable.** The passes are standard ERC721s. `_update` is not overridden to block
  transfers, so external marketplaces can list and settle normally.
- **Snapshot-based revenue.** Annual revenue for the Revenue Pass belongs to whoever holds the
  token at the yearly snapshot time. The snapshot, revenue calculation, and payout all happen
  off-chain; only the settlement summary is recorded on-chain via the registry.
- **Royalties (ERC2981).** Royalty info is advisory. Many external marketplaces do not enforce
  ERC2981, so on-chain royalty payment is only guaranteed for sales through `ArcNovaMarketplace`.

## Getting started

```bash
npm install
npm run compile
```

## Deployment

Configure the required environment variables (see `.env.example`):

```bash
cp .env.example .env
# then fill in PRIVATE_KEY, RPC URLs, SIGNER_ADDRESS, TREASURY_ADDRESS, etc.
```

Deploy to a target network (Base or BSC — both support the Cancun EVM):

```bash
npx hardhat run scripts/deploy.ts --network base
npx hardhat run scripts/deploy.ts --network bsc
```

After deployment, configure the marketplace payment options:

```text
marketplace.setAllowedPaymentToken(<stablecoin>, true)
marketplace.setNativePaymentEnabled(true)
```

## Compiler settings

```
solidity: {
  version: "0.8.24",
  settings: {
    optimizer: { enabled: true, runs: 200 },
    viaIR: true,
    evmVersion: "cancun"
  }
}
```

## License

MIT
