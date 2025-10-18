// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {Script, console2} from "forge-std/Script.sol";
import {DripJacket} from "../src/DripJackpot.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

contract DeployDripJacket is Script {
    function run() external returns (address proxyAddr) {
        address owner = msg.sender;

        address faucet = vm.envAddress("FAUCET_PROXY");
        address raffle = vm.envAddress("RAFFLE_PROXY");

        vm.startBroadcast();

        DripJacket impl = new DripJacket();
        bytes memory initData = abi.encodeWithSelector(DripJacket.initialize.selector, owner, faucet, raffle);
        ERC1967Proxy proxy = new ERC1967Proxy(address(impl), initData);
        vm.stopBroadcast();

        proxyAddr = address(proxy);
        console2.log("DripJacket proxy:", proxyAddr);
    }
}
