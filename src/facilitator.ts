import express from "express";
import { paymentMiddleware } from "x402-express";
import { Facilitator, createExpressAdapter } from "@x402-sovereign/core";
import { baseSepolia } from "viem/chains";
import * as dotenv from 'dotenv';
dotenv.config();

const app = express();

app.use(express.json());

const facilitator = new Facilitator({
  evmPrivateKey: process.env.PRIVATE_KEY as `0x${string}`,
  networks: [baseSepolia],
});

createExpressAdapter(facilitator, app, "/facilitator");

app.get("/protected-route", (req, res) => {
  res.json({ message: "This content is behind a paywall" });
});

const PORT = process.env.PORT || 3000;
app.listen(PORT, ()=> {console.log("Facilitator running on port:", PORT)});

