// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {Script, console2} from "forge-std/Script.sol";
import {Faucet} from "../src/Faucet.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

contract DeployFaucet is Script {
    function run() external returns (address proxyAddr) {
        address owner = msg.sender;
        uint256 dailyAmount = vm.envUint("FAUCET_DAILY_WEI");

        vm.startBroadcast();
        Faucet impl = new Faucet();
        bytes memory initData = abi.encodeWithSelector(Faucet.initialize.selector, dailyAmount, owner);
        ERC1967Proxy proxy = new ERC1967Proxy(address(impl), initData);
        vm.stopBroadcast();

        proxyAddr = address(proxy);
        console2.log("Faucet proxy:", proxyAddr);
    }
}
