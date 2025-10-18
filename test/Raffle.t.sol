// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "forge-std/Test.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {Raffle} from "../src/Raffle.sol";
import {MockVRFCoordinatorV2_5} from "./mocks/MockVRFCoordinatorV2_5.sol";
import {PausableUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";

contract RaffleTest is Test {
    Raffle raffle;
    MockVRFCoordinatorV2_5 mockCoord;

    address owner;
    address faucetBeneficiary;

    address p1;
    address p2;
    address p3;

    uint256 constant BASE_TIME = 1_700_000_000;
    uint256 constant ENTRY = 0.1 ether;
    uint256 constant WEEK = 7 days;

    // VRF config (dummy)
    bytes32 keyHash = bytes32(uint256(123));
    uint256 subId = 1;
    uint32 cbGas = 300000;
    uint16 confs = 3;
    uint32 words = 1;

    function setUp() public {
        vm.warp(BASE_TIME);

        owner = makeAddr("owner");
        faucetBeneficiary = makeAddr("faucet");
        p1 = makeAddr("p1");
        p2 = makeAddr("p2");
        p3 = makeAddr("p3");

        // 1) Deploy mock coordinator FIRST
        mockCoord = new MockVRFCoordinatorV2_5();

        // 2) Deploy Raffle IMPLEMENTATION with the mock address in constructor
        //    (VRF base stores the coordinator as an immutable, so this must be correct now)
        Raffle impl = new Raffle(address(mockCoord));

        // 3) Initialize proxy with the same mock address
        bytes memory data = abi.encodeWithSelector(
            Raffle.initialize.selector,
            owner,
            faucetBeneficiary,
            address(mockCoord),
            keyHash,
            subId,
            cbGas,
            confs,
            words
        );
        ERC1967Proxy proxy = new ERC1967Proxy(address(impl), data);
        raffle = Raffle(payable(address(proxy)));

        // 4) Tell the mock which raffle to callback
        mockCoord.setRaffle(address(raffle));

        // Configure economics in proxy storage
        vm.prank(owner);
        raffle.setEntryFee(ENTRY);

        // Fund participants
        vm.deal(p1, 1 ether);
        vm.deal(p2, 1 ether);
        vm.deal(p3, 1 ether);
    }

    function _enter(address user) internal {
        vm.prank(user);
        raffle.enter{value: ENTRY}();
    }

    function test_Enter_ExactFee_AndPot() public {
        _enter(p1);
        _enter(p2);

        (,,,,,, uint256 totalEntries) = raffle.rounds(1);
        assertEq(raffle.potWei(1), ENTRY * 2);
        assertEq(totalEntries, 2);
    }

    function test_CheckUpkeep_FalseBeforeWeek() public view {
        (bool need,) = raffle.checkUpkeep("");
        assertFalse(need);
    }

    function test_PerformUpkeep_RevertsBeforeWeek() public {
        _enter(p1);
        // Use this if contract uses custom error:
        // vm.expectRevert(abi.encodeWithSignature("DrawPending()"));
        // Or, if it's a plain require without data:
        vm.expectRevert();
        raffle.performUpkeep("");
    }

    function test_FullFlow_Draw_Payout_NextRound() public {
        _enter(p1);
        _enter(p2);
        _enter(p3);

        // advance to draw time
        vm.warp(BASE_TIME + WEEK);

        // ask Automation to request randomness
        raffle.performUpkeep("");

        uint256 pot = ENTRY * 3; // 0.3 ETH
        uint256 prize = (pot * 9000) / 10000; // 0.27
        uint256 remainder = pot - prize; // 0.03

        // choose randomWords[0] = 5 => winner index = 5 % 3 = 2 (p3)
        address expectedWinner = p3;
        uint256 expectedWinnerBefore = 1 ether - ENTRY;

        // The mock (which is the stored coordinator) calls back
        mockCoord.fulfill(1, _asArray(5));

        // round 1 closed
        (uint256 id,, uint64 end, bool drawn, address winner, uint256 recordedPrize, uint256 totalEntries) =
            raffle.rounds(1);
        assertEq(id, 1);
        assertTrue(drawn);
        assertGt(end, 0);
        assertEq(totalEntries, 3);
        assertEq(winner, expectedWinner);
        assertEq(recordedPrize, prize);

        // payouts
        assertEq(expectedWinner.balance, expectedWinnerBefore + prize);
        assertEq(faucetBeneficiary.balance, remainder);

        // next round started (round 2)
        assertEq(raffle.currentId(), 2);
        assertEq(raffle.potWei(2), 0);

        // read round 2 for sanity
        (uint256 id2, uint64 start2,, bool drawn2,,,) = raffle.rounds(2);
        assertEq(id2, 2);
        assertFalse(drawn2);
        assertEq(start2, end); // starts immediately after
    }

    function test_PauseBlocksEnterAndPerform() public {
        vm.prank(owner);
        raffle.pause();

        vm.prank(p1);
        vm.expectRevert(PausableUpgradeable.EnforcedPause.selector);
        raffle.enter{value: ENTRY}();

        vm.expectRevert(PausableUpgradeable.EnforcedPause.selector);
        raffle.performUpkeep("");
    }

    function test_SetEntryFee_OnlyOwner() public {
        vm.prank(owner);
        raffle.setEntryFee(0.2 ether);

        vm.expectRevert();
        raffle.setEntryFee(0.3 ether);
    }

    function _asArray(uint256 v) internal pure returns (uint256[] memory arr) {
        arr = new uint256[](1);
        arr[0] = v;
    }
}
