import express from "express";
import * as dotenv from "dotenv";
import { paymentMiddleware } from "x402-express";
import { exact } from "x402/schemes"
import {
  keccak256,
  encodeAbiParameters,
  parseAbiParameters,
} from "viem";
import { ethers } from "ethers";
import { privateKeyToAddress } from "viem/accounts";
dotenv.config();

const app = express();

const FACILITATOR_URL = "http://localhost:3000/facilitator";
const SERVER_PRIVATE_KEY = process.env.SERVER_PRIVATE_KEY || "";
const BOND_ESCROW_ADDRESS = process.env.BOND_ESCROW_ADDRESS || "";
const CHAIN_ID = 84532;

if (!SERVER_PRIVATE_KEY) {
  console.error("SERVER_PRIVATE_KEY not set");
  process.exit(1);
}

const sellerWallet = new ethers.Wallet(SERVER_PRIVATE_KEY);

async function signRefund(
  requestCommitment: string,
  amount: bigint
): Promise<string> {
  const domain = {
    name: "BondedEscrow",
    version: "1",
    chainId: CHAIN_ID,
    verifyingContract: BOND_ESCROW_ADDRESS,
  };

  const types = {
    RefundClaim: [
      { name: "requestCommitment", type: "bytes32" },
      { name: "amount", type: "uint256" },
    ],
  };

  const value = {
    requestCommitment: requestCommitment,
    amount: amount,
  };

  return await sellerWallet.signTypedData(domain, types, value);
}

app.use(
  paymentMiddleware(privateKeyToAddress(SERVER_PRIVATE_KEY), {
    "/premium": {
      price: "0.001",
      network: "base-sepolia",
      config: { description: "Premium JSON" },
    },
    "/fail": {
      price: "0.001",
      network: "base-sepolia",
      config: { description: "Premium JSON" },
    },
  }, {
    url: FACILITATOR_URL
  })
);

app.get("/premium", (_, res) => {
  res.json({ success: true, secret: "premium content" });
});

app.get("/escrow", (_, res) => {
  res.json({ success: true, address: BOND_ESCROW_ADDRESS });
});

// seller must sign if the request is failed 
app.get("/fail", async (req, res) => {
  const xpay = req.header("x-payment") || "";
  const decoded = exact.evm.decodePayment(xpay);

  const proto = req.get("x-forwarded-proto") || req.protocol;
  const host = req.get("x-forwarded-host") || req.get("host");
  const fullUrl = `${proto}://${host}${req.originalUrl}`;
  const method = "GET";
  const window = "60";
  const requestCommitment = keccak256(
    encodeAbiParameters(
      parseAbiParameters("string method, string url, bytes xpay, string window"),
      [method, fullUrl, `0x${Buffer.from(xpay, "utf8").toString("hex")}` as `0x${string}`, window]
    )
  );

  const amountAtomic = BigInt(decoded.payload.authorization.value);
  const signature = await signRefund(requestCommitment, amountAtomic);
  
  // simulating error response 
  res.status(400).json({
    success: false,
    code: "INTERNAL_ERROR",
    requestCommitment,
    refund: {
      amount: amountAtomic.toString(),
      signature
    }
  });
});

app.listen(4000, () => console.log("Server running on http://localhost:4000"));