// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

import "forge-std/Script.sol";
import "../src/BondedEscrow.sol";

contract SetupScript is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address poolAddress = vm.envAddress("ESCROW_ADDRESS");
        address usdcAddress = vm.envAddress("USDC_ADDRESS");

        uint256 depositAmount = 1e6;

        vm.startBroadcast(deployerPrivateKey);

        BondedEscrow pool = BondedEscrow(poolAddress);
        IERC20 usdc = IERC20(usdcAddress);

        usdc.approve(poolAddress, depositAmount);
        console.log("Approved", depositAmount / 1e6, "USDC");

        pool.deposit(depositAmount);
        console.log("Deposited", depositAmount / 1e6, "USDC to pool");

        vm.stopBroadcast();
    }
}
