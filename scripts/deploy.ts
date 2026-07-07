import { ethers, network } from "hardhat";

/**
 * Per-chain deployment config. Fill in real addresses before mainnet deploy.
 * signer  = backend EIP712 signer (shared by both passes)
 * treasury/royaltyReceiver = ArcNova treasury
 */
type ChainConfig = {
  signer: string;
  treasury: string;
  royaltyReceiver: string;
  royaltyFeeNumerator: number; // 500 == 5%
  revenuePassMaxSupply: number;
  utilityPassMaxSupply: number;
  baseURIRevenue: string;
  baseURIUtility: string;
  marketplaceFeeBps: number; // 250 == 2.5%
};

const CONFIGS: Record<string, ChainConfig> = {
  base: {
    signer: process.env.SIGNER_ADDRESS || "",
    treasury: process.env.TREASURY_ADDRESS || "",
    royaltyReceiver: process.env.TREASURY_ADDRESS || "",
    royaltyFeeNumerator: 500,
    revenuePassMaxSupply: 100,
    utilityPassMaxSupply: 10000,
    baseURIRevenue: process.env.BASE_URI_REVENUE || "",
    baseURIUtility: process.env.BASE_URI_UTILITY || "",
    marketplaceFeeBps: 250,
  },
  bsc: {
    signer: process.env.SIGNER_ADDRESS || "",
    treasury: process.env.TREASURY_ADDRESS || "",
    royaltyReceiver: process.env.TREASURY_ADDRESS || "",
    royaltyFeeNumerator: 500,
    revenuePassMaxSupply: 100,
    utilityPassMaxSupply: 10000,
    baseURIRevenue: process.env.BASE_URI_REVENUE || "",
    baseURIUtility: process.env.BASE_URI_UTILITY || "",
    marketplaceFeeBps: 250,
  },
};

async function main() {
  const cfg = CONFIGS[network.name];
  if (!cfg) throw new Error(`No deploy config for network ${network.name}`);
  if (!cfg.signer || !cfg.treasury) {
    throw new Error("SIGNER_ADDRESS and TREASURY_ADDRESS env vars are required");
  }

  const [deployer] = await ethers.getSigners();
  console.log(`Deploying to ${network.name} with ${deployer.address}`);

  const RevenuePass = await ethers.getContractFactory("ArcNovaAnnualRevenuePass");
  const revenuePass = await RevenuePass.deploy(
    "ArcNova Annual Revenue Pass",
    "ARP",
    cfg.revenuePassMaxSupply,
    cfg.signer,
    cfg.royaltyReceiver,
    cfg.royaltyFeeNumerator,
    cfg.baseURIRevenue,
    deployer.address
  );
  await revenuePass.waitForDeployment();
  console.log("ArcNovaAnnualRevenuePass:", await revenuePass.getAddress());

  const UtilityPass = await ethers.getContractFactory("ArcNovaUtilityPass");
  const utilityPass = await UtilityPass.deploy(
    "ArcNova Utility Pass",
    "AUP",
    cfg.utilityPassMaxSupply,
    cfg.signer,
    cfg.royaltyReceiver,
    cfg.royaltyFeeNumerator,
    cfg.baseURIUtility,
    deployer.address
  );
  await utilityPass.waitForDeployment();
  console.log("ArcNovaUtilityPass:", await utilityPass.getAddress());

  const Registry = await ethers.getContractFactory("ArcNovaRevenueRegistry");
  const registry = await Registry.deploy(deployer.address);
  await registry.waitForDeployment();
  console.log("ArcNovaRevenueRegistry:", await registry.getAddress());

  const Marketplace = await ethers.getContractFactory("ArcNovaMarketplace");
  const marketplace = await Marketplace.deploy(
    cfg.treasury,
    cfg.marketplaceFeeBps,
    deployer.address
  );
  await marketplace.waitForDeployment();
  console.log("ArcNovaMarketplace:", await marketplace.getAddress());

  console.log("\nDone. Remember to configure marketplace payment tokens post-deploy:");
  console.log("  marketplace.setAllowedPaymentToken(<stablecoin>, true)");
  console.log("  marketplace.setNativePaymentEnabled(true)");
}

main().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
