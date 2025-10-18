// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {Script, console2} from "forge-std/Script.sol";
import {Raffle} from "../src/Raffle.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

contract DeployRaffle is Script {
    function run() external returns (address proxyAddr) {
        address owner = msg.sender;
        address beneficiary = vm.envAddress("FAUCET_PROXY"); // faucet receives 10%
        address coordinator = vm.envAddress("VRF_COORDINATOR"); // Chainlink VRF Sepolia address
        bytes32 keyHash = vm.envBytes32("VRF_KEYHASH");
        uint256 subId = vm.envUint("VRF_SUB_ID");
        uint32 cbGas = uint32(vm.envUint("VRF_CALLBACK_GAS"));
        uint16 confs = uint16(vm.envUint("VRF_MIN_CONF"));
        uint32 numWords = uint32(vm.envUint("VRF_NUM_WORDS"));

        vm.startBroadcast();
        Raffle impl = new Raffle(coordinator);
        bytes memory initData = abi.encodeWithSelector(
            Raffle.initialize.selector,
            owner,
            beneficiary,
            coordinator,
            keyHash,
            subId,
            cbGas,
            confs,
            numWords
        );
        ERC1967Proxy proxy = new ERC1967Proxy(address(impl), initData);
        vm.stopBroadcast();

        proxyAddr = address(proxy);
        console2.log("Raffle proxy:", proxyAddr);
    }
}
