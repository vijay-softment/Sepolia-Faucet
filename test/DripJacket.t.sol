// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "forge-std/Test.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {Faucet} from "../src/Faucet.sol";
import {Raffle} from "../src/Raffle.sol";
import {DripJacket} from "../src/DripJackpot.sol"; // keep your path/name
import {MockVRFCoordinatorV2_5} from "../test/mocks/MockVRFCoordinatorV2_5.sol";
import {PausableUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";

contract DripJacketTest is Test {
    Faucet faucet;
    Raffle raffle;
    DripJacket jacket;
    MockVRFCoordinatorV2_5 mockCoord;

    address owner;
    address user;

    uint256 constant BASE_TIME = 1_700_000_000;
    uint256 constant DAILY = 0.1 ether;
    uint256 constant ENTRY = 0.1 ether;

    // VRF cfg
    bytes32 keyHash = bytes32(uint256(123));
    uint256 subId = 1;
    uint32 cbGas = 300000;
    uint16 confs = 3;
    uint32 words = 1;

    function setUp() public {
        vm.warp(BASE_TIME);

        owner = makeAddr("owner");
        user = makeAddr("user");

        // ---------- Faucet (UUPS proxy) ----------
        Faucet implF = new Faucet();
        bytes memory dataF = abi.encodeWithSelector(Faucet.initialize.selector, DAILY, owner);
        ERC1967Proxy proxyF = new ERC1967Proxy(address(implF), dataF);
        faucet = Faucet(payable(address(proxyF)));
        vm.deal(address(faucet), 5 ether);

        // ---------- VRF mock ----------
        mockCoord = new MockVRFCoordinatorV2_5();

        // ---------- Raffle (UUPS proxy) ----------
        // IMPORTANT: pass the real coordinator address to the IMPLEMENTATION constructor
        // because VRF base stores it as an immutable in runtime code.
        Raffle implR = new Raffle(address(mockCoord));

        bytes memory dataR = abi.encodeWithSelector(
            Raffle.initialize.selector,
            owner, // raffle owner
            address(faucet), // beneficiary for 10%
            address(mockCoord), // coordinator (same as constructor arg)
            keyHash,
            subId,
            cbGas,
            confs,
            words
        );
        ERC1967Proxy proxyR = new ERC1967Proxy(address(implR), dataR);
        raffle = Raffle(payable(address(proxyR)));

        // Allow the mock to callback into the raffle proxy
        mockCoord.setRaffle(address(raffle));

        // Set entry fee in proxy storage (initializer didn't include it)
        vm.prank(owner);
        raffle.setEntryFee(ENTRY);

        // ---------- DripJacket (UUPS proxy) ----------
        DripJacket implJ = new DripJacket();
        bytes memory dataJ = abi.encodeWithSelector(
            DripJacket.initialize.selector,
            owner, // jacket owner
            address(faucet),
            address(raffle)
        );
        ERC1967Proxy proxyJ = new ERC1967Proxy(address(implJ), dataJ);
        jacket = DripJacket(payable(address(proxyJ)));

        // Transfer ownership of Faucet & Raffle to the Jacket so its forwarding admin
        // functions (setDailyAmount / setEntryFee) are authorized.
        vm.startPrank(owner);
        faucet.transferOwnership(address(jacket));
        raffle.transferOwnership(address(jacket));
        vm.stopPrank();

        // user funds
        vm.deal(user, 1 ether);
    }

    function test_ForwardClaim() public {
        uint256 before = user.balance;

        vm.prank(user);
        jacket.claimFor(user);

        assertEq(user.balance, before + DAILY);
        assertEq(faucet.lastClaimAt(user), BASE_TIME);
    }

    function test_ForwardEnterRaffle() public {
        vm.prank(user);
        jacket.enterRaffle{value: ENTRY}();
        assertEq(raffle.potWei(1), ENTRY);
    }

    function test_OwnerForwardsSetters() public {
        // Jacket is owner of Faucet & Raffle now
        vm.prank(owner);
        jacket.setDailyAmount(0.2 ether);
        assertEq(faucet.dailyAmount(), 0.2 ether);

        vm.prank(owner);
        jacket.setEntryFee(0.2 ether);
    }

    function test_PauseBlocksBoth() public {
        vm.prank(owner);
        jacket.pause();

        vm.prank(user);
        vm.expectRevert(PausableUpgradeable.EnforcedPause.selector);
        jacket.claimFor(user);

        vm.prank(user);
        vm.expectRevert(PausableUpgradeable.EnforcedPause.selector);
        jacket.enterRaffle{value: ENTRY}();
    }

    function test_OnlyOwnerSetters() public {
        // non-owner cannot call jacket admin
        vm.expectRevert();
        jacket.setDailyAmount(0.3 ether);

        vm.expectRevert();
        jacket.setEntryFee(0.3 ether);
    }
}
