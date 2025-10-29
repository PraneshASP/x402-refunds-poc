import axios from "axios";
import { config } from "dotenv";
import { createSigner } from "x402/types";
import { createPaymentHeader, selectPaymentRequirements } from "x402/client";
import {
  keccak256,
  encodeAbiParameters,
  parseAbiParameters,
} from "viem";
import * as fs from "fs";
import { ethers } from "ethers";

config();

const CLIENT_PRIVATE_KEY = process.env.CLIENT_PRIVATE_KEY;

const BASE_URL = " http://localhost:4000";
const ENDPOINT = "/fail";
const NETWORK = "base-sepolia";

const ESCROW_ABI = [
  "function isHealthy() external view returns (uint256 currentBalance, uint256 minimumBond, bool healthy)",
  "function claimRefund(bytes32 requestCommitment, uint256 amount, bytes signature) external"
];

if (!CLIENT_PRIVATE_KEY) {
  console.error("Missing CLIENT_PRIVATE_KEY in environment variables");
  process.exit(1);
}

function computeRequestCommitment(args: {
  method: string; url: string; xPayment: string; window: string;
}): `0x${string}` {
  return keccak256(
    encodeAbiParameters(
      parseAbiParameters("string method, string url, bytes xpay, string window"),
      [args.method, args.url, `0x${Buffer.from(args.xPayment, "utf8").toString("hex")}` as `0x${string}`, args.window]
    )
  );
}

async function getEscrowAddress(): Promise<string> {
  try {
    const response = await axios.get(`${BASE_URL}/escrow`);
    if (response.data.success && response.data.address) {
      return response.data.address;
    }
    throw new Error("Escrow address not available in server response");
  } catch (error: any) {
    throw new Error(`Failed to fetch escrow address: ${error.message}`);
  }
}

async function checkEscrowHealth(poolAddress: string): Promise<void> {
  const provider = new ethers.JsonRpcProvider("http://localhost:8545");
  const pool = new ethers.Contract(poolAddress, ESCROW_ABI, provider);

  console.log("\n--- Checking Escrow Health ---");
  const [currentBalance, minimumBond, healthy] = await pool.isHealthy();
  console.log(`Escrow Address: ${poolAddress}`);
  console.log(`Current Balance: ${ethers.formatUnits(currentBalance, 6)} USDC`);
  console.log(`Minimum Bond: ${ethers.formatUnits(minimumBond, 6)} USDC`);
  console.log("health check success");

  if (!healthy) {
    throw new Error("Escrow is not healthy - insufficient bond");
  }
}

async function claimRefund(
  poolAddress: string,
  requestCommitment: string,
  amount: string,
  signature: string
): Promise<void> {
  const provider = new ethers.JsonRpcProvider("http://localhost:8545");
  const wallet = new ethers.Wallet(CLIENT_PRIVATE_KEY!, provider);
  const pool = new ethers.Contract(poolAddress, ESCROW_ABI, wallet);

  console.log("\n--- Claiming Refund ---");

  console.log("Sending refund claim transaction...");
  const tx = await pool.claimRefund(requestCommitment, amount, signature);
  console.log(`Transaction hash: ${tx.hash}`);

  console.log("Waiting for confirmation...");
  await tx.wait();
  console.log("Refund claim success");
}


async function main() {
  // Fetch escrow address from server and check health
  const escrowAddress = await getEscrowAddress();
  await checkEscrowHealth(escrowAddress);

  const url = new URL(BASE_URL + ENDPOINT).toString();
  console.log(`\nRequesting ${url}`);

  const r402 = await axios.get(url, { validateStatus: () => true });
  if (r402.status !== 402) {
    console.error(`Expected 402, got ${r402.status}`);
    process.exit(1);
  }
  console.log("Received 402 payment required response");

  const { x402Version, accepts } = r402.data as {
    x402Version: number; accepts: any[];
  };
  const window = "60";

  const signer = await createSigner(NETWORK, CLIENT_PRIVATE_KEY);
  const selected = selectPaymentRequirements(accepts, NETWORK, "exact");

  if (!selected?.maxAmountRequired) {
    console.error("No payment requirements matched");
    process.exit(1);
  }
  // console.log(`Payment amount: (${selected.maxAmountRequired})`);

  const xPayment: string = await createPaymentHeader(
    signer,
    x402Version,
    selected,
    undefined
  );

  const requestCommitment = computeRequestCommitment({ method: "GET", url, xPayment, window });
  // console.log(`Request commitment: ${requestCommitment}`);

  console.log("making paid request...");
  const paidResponse = await axios.get(url, {
    headers: { "x-payment": xPayment },
    validateStatus: () => true
  });

  if (paidResponse.data.success === false && paidResponse.data.refund) {
    console.log("request failed!!! - attempting to claim refund");
    const refundBundle = {
      requestCommitment: paidResponse.data.requestCommitment,
      amount: paidResponse.data.refund.amount,
      signature: paidResponse.data.refund.signature
    };

    const refundFile = `refund-${requestCommitment.slice(0, 10)}.json`;
    fs.writeFileSync(refundFile, JSON.stringify(refundBundle, null, 2));
    console.log(`refund receipt saved to ${refundFile}`);

    await claimRefund(
      escrowAddress,
      refundBundle.requestCommitment,
      refundBundle.amount,
      refundBundle.signature
    );
  } else  {
    console.log("Request success:", paidResponse.data);
  }
}

main().catch((e) => {
  console.error("Error:", e.message);
  process.exit(1);
});


