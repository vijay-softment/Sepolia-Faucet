// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "forge-std/Test.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {Faucet} from "../src/Faucet.sol";
// at top of Faucet.t.sol
import {PausableUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";

contract FaucetTest is Test {
    Faucet faucet;

    address owner;
    address alice;
    address bob;

    uint256 constant BASE_TIME = 1_700_000_000;
    uint256 constant DAILY = 0.1 ether;

    function setUp() public {
        vm.warp(BASE_TIME);

        owner = makeAddr("owner");
        alice = makeAddr("alice");
        bob = makeAddr("bob");

        // impl + proxy (UUPS)
        Faucet impl = new Faucet();
        bytes memory data = abi.encodeWithSelector(Faucet.initialize.selector, DAILY, owner);
        ERC1967Proxy proxy = new ERC1967Proxy(address(impl), data);
        faucet = Faucet(payable(address(proxy)));

        // fund faucet
        vm.deal(address(faucet), 10 ether);
    }

    function test_Init_OwnerAndDailyAmount() public {
        vm.prank(owner);
        faucet.setDailyAmount(DAILY); // no revert (owner)
        assertEq(faucet.dailyAmount(), DAILY);
    }

    function test_ClaimFor_SucceedsAndRecordsTime() public {
        uint256 before = alice.balance;

        vm.prank(bob); // anyone can trigger for someone else
        faucet.claimFor(alice);

        assertEq(alice.balance, before + DAILY);
        assertEq(faucet.lastClaimAt(alice), BASE_TIME);
    }

    function test_ClaimRespectsCooldown() public {
        vm.prank(bob);
        faucet.claimFor(alice);

        // before 1 day -> revert
        vm.expectRevert(abi.encodeWithSignature("AlreadyClaimed(uint256)", BASE_TIME));
        vm.prank(bob);
        faucet.claimFor(alice);

        // advance 1 day
        vm.warp(BASE_TIME + 1 days);
        vm.prank(bob);
        faucet.claimFor(alice); // ok
    }

    function test_ClaimFails_InsufficientBalance() public {
        // drain faucet
        vm.deal(address(faucet), 0.05 ether);

        vm.expectRevert(abi.encodeWithSignature("InsufficientFaucetBalance()"));
        vm.prank(bob);
        faucet.claimFor(alice);
    }

    function test_Pause_Unpause() public {
        vm.prank(owner);
        faucet.pause();

        vm.expectRevert(PausableUpgradeable.EnforcedPause.selector);
        vm.prank(bob);
        faucet.claimFor(alice);

        vm.prank(owner);
        faucet.unpause();

        vm.prank(bob);
        faucet.claimFor(alice); // ok
    }

    function test_SetDailyAmount_OnlyOwner() public {
        vm.prank(owner);
        faucet.setDailyAmount(0.2 ether);
        assertEq(faucet.dailyAmount(), 0.2 ether);

        vm.expectRevert(); // Ownable revert
        faucet.setDailyAmount(0.3 ether);
    }

    function test_TipAndReceive() public {
        address tipper = makeAddr("tipper");
        vm.deal(tipper, 1 ether);

        vm.prank(tipper);
        faucet.tip{value: 0.4 ether}();

        vm.prank(tipper);
        (bool ok,) = payable(address(faucet)).call{value: 0.6 ether}("");
        assertTrue(ok);

        assertEq(address(faucet).balance, 10 ether + 1 ether);
    }

    function test_ZeroRecipient_Reverts() public {
        vm.expectRevert(abi.encodeWithSignature("InvalidRecipient()"));
        faucet.claimFor(address(0));
    }
}
