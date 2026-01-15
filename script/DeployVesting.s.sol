// SPDX-License-Identifier: MIT
pragma solidity 0.8.27;

import {Script, console} from "forge-std/Script.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {MawariVestingSchedule} from "../src/MawariVesting.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

contract DeployVesting is Script {
    function run() public {
        // Required environment variables:
        // - PRIVATE_KEY: Deployer's private key
        // - TOKEN_ADDRESS: ERC20 token address to vest
        // - ROLE_BASED_ENABLED: boolean to enable role-based claiming
        // - OWNER: owner address

        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address tokenAddress = vm.envAddress("TOKEN_ADDRESS");
        bool roleBasedEnabled = vm.envBool("ROLE_BASED_ENABLED");

        address owner = vm.envAddress("OWNER");

        vm.startBroadcast(deployerPrivateKey);

        // Deploy implementation contract
        MawariVestingSchedule implementation = new MawariVestingSchedule();

        // Deploy proxy contract
        ERC1967Proxy proxy = new ERC1967Proxy(
            address(implementation),
            abi.encodeWithSelector(
                MawariVestingSchedule.initialize.selector, IERC20(tokenAddress), owner, roleBasedEnabled
            )
        );

        MawariVestingSchedule vesting = MawariVestingSchedule(address(proxy));

        console.log("MawariVestingSchedule implementation deployed at:", address(implementation));
        console.log("MawariVestingSchedule proxy deployed at:", address(vesting));
        console.log("Token:", tokenAddress);
        console.log("Role-based claiming enabled:", roleBasedEnabled);

        vm.stopBroadcast();
    }
}
