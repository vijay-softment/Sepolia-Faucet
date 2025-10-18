// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {Script, console2} from "forge-std/Script.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

import {Faucet} from "../src/Faucet.sol";
import {Raffle} from "../src/Raffle.sol";
import {DripJacket} from "../src/DripJackpot.sol";

interface IOwnableUp {
    function owner() external view returns (address);

    function transferOwnership(address newOwner) external;
}

contract DeployAll is Script {
    struct Cfg {
        address ownerEOA; // who runs the deploy and will temporarily own things
        uint256 faucetDailyWei; // e.g. 0.1 ether
        // VRF params
        address vrfCoordinator; // Sepolia coordinator
        bytes32 vrfKeyHash;
        uint256 vrfSubId;
        uint32 vrfCallbackGas;
        uint16 vrfMinConf;
        uint32 vrfNumWords;
        // optional initial faucet funding in wei
        uint256 initialFaucetFunding;
    }

    function _cfgFromEnv() internal view returns (Cfg memory c) {
        c.ownerEOA = msg.sender;
        c.faucetDailyWei = vm.envUint("FAUCET_DAILY_WEI");
        c.vrfCoordinator = vm.envAddress("VRF_COORDINATOR");
        c.vrfKeyHash = vm.envBytes32("VRF_KEYHASH");
        c.vrfSubId = vm.envUint("VRF_SUB_ID");
        c.vrfCallbackGas = uint32(vm.envUint("VRF_CALLBACK_GAS"));
        c.vrfMinConf = uint16(vm.envUint("VRF_MIN_CONF"));
        c.vrfNumWords = uint32(vm.envUint("VRF_NUM_WORDS"));

        // optional; default to 0 if not set
        try vm.envUint("FAUCET_INITIAL_FUND_WEI") returns (uint256 v) {
            c.initialFaucetFunding = v;
        } catch {}
    }

    function run() external returns (address faucetProxy, address raffleProxy, address jacketProxy) {
        Cfg memory c = _cfgFromEnv();

        vm.startBroadcast(); // uses PRIVATE_KEY / --sender

        // 1) Faucet (owner = deployer for now)
        Faucet faucetImpl = new Faucet();
        bytes memory fInit = abi.encodeWithSelector(Faucet.initialize.selector, c.faucetDailyWei, c.ownerEOA);
        ERC1967Proxy fProxy = new ERC1967Proxy(address(faucetImpl), fInit);
        faucetProxy = address(fProxy);
        console2.log("Faucet proxy:", faucetProxy);

        // 2) Raffle (beneficiary = faucet, owner = deployer for now)
        Raffle raffleImpl = new Raffle(c.vrfCoordinator);
        bytes memory rInit = abi.encodeWithSelector(
            Raffle.initialize.selector,
            c.ownerEOA,
            faucetProxy, // 10% goes to faucet
            c.vrfCoordinator,
            c.vrfKeyHash,
            c.vrfSubId,
            c.vrfCallbackGas,
            c.vrfMinConf,
            c.vrfNumWords
        );
        ERC1967Proxy rProxy = new ERC1967Proxy(address(raffleImpl), rInit);
        raffleProxy = address(rProxy);
        console2.log("Raffle proxy:", raffleProxy);

        // 3) DripJacket (owner = deployer, references faucet/raffle)
        DripJacket jacketImpl = new DripJacket();
        bytes memory jInit =
            abi.encodeWithSelector(DripJacket.initialize.selector, c.ownerEOA, faucetProxy, raffleProxy);
        ERC1967Proxy jProxy = new ERC1967Proxy(address(jacketImpl), jInit);
        jacketProxy = address(jProxy);
        console2.log("DripJacket proxy:", jacketProxy);

        // 4) OPTIONAL: fund faucet once so claims work immediately
        if (c.initialFaucetFunding > 0) {
            (bool ok,) = payable(faucetProxy).call{value: c.initialFaucetFunding}("");
            require(ok, "fund faucet failed");
            console2.log("Funded faucet with:", c.initialFaucetFunding);
        }

        // 5) OWNERSHIP HANDOFF: make DripJacket the admin of Faucet and Raffle
        //    (so you can manage both via a single coordinator)
        IOwnableUp(faucetProxy).transferOwnership(jacketProxy);
        IOwnableUp(raffleProxy).transferOwnership(jacketProxy);
        console2.log("Transferred ownership of Faucet & Raffle to DripJacket");

        vm.stopBroadcast();

        // Final sanity logs
        console2.log("Faucet.owner:", IOwnableUp(faucetProxy).owner());
        console2.log("Raffle.owner:", IOwnableUp(raffleProxy).owner());
    }
}
