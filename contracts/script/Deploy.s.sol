// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

import "forge-std/Script.sol";
import "../src/BondedEscrow.sol";

contract DeployScript is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address usdcAddress = vm.envAddress("USDC_ADDRESS");
        address sellerAddress = vm.envAddress("SELLER_ADDRESS");

        uint256 minBond = 1e6;

        vm.startBroadcast(deployerPrivateKey);

        BondedEscrow pool = new BondedEscrow(
            usdcAddress,
            minBond,
            sellerAddress
        );

        console.log("BondedEscrow deployed at:", address(pool));
        vm.stopBroadcast();
    }
}
