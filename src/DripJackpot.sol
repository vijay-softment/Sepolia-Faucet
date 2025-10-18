// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {PausableUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import {ReentrancyGuardUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";

/// @title DripJacket Coordinator
/// @notice Thin upgradable facade that forwards calls to Faucet and Raffle, adding global pause/ownership.
/// @dev UUPS (Ownable) + Pausable + ReentrancyGuard. Does not custody funds.

interface IFaucet {
    function claimFor(address recipient) external;

    function lastClaimAt(address recipient) external view returns (uint256);

    function dailyAmount() external view returns (uint256);

    function setDailyAmount(uint256 newAmount) external;

    // new view helpers
    function faucetBalance() external view returns (uint256);

    function canClaim(address user) external view returns (bool);

    function nextClaimAt(address user) external view returns (uint256);

    function secondsUntilNextClaim(address user) external view returns (uint256);

    function pause() external;

    function unpause() external;
}

interface IRaffle {
    function enter() external payable;

    function currentId() external view returns (uint256);

    function participantsOf(uint256 roundId) external view returns (address[] memory);

    function setEntryFee(uint256 newAmount) external;

    function pot() external view returns (uint256);

    function potOf(uint256 roundId) external view returns (uint256);

    function participantCount(uint256 roundId) external view returns (uint256);

    function timeUntilDraw() external view returns (uint256);

    function isDrawReady() external view returns (bool);

    // owner
    function setBeneficiaryFaucet(address) external;

    // optional owner ops
    function pause() external;

    function unpause() external;
}

contract DripJacket is
    Initializable,
    UUPSUpgradeable,
    OwnableUpgradeable,
    PausableUpgradeable,
    ReentrancyGuardUpgradeable
{
    IFaucet public faucet;
    IRaffle public raffle;

    event DailyAmountForwarded(uint256 newAmount);
    event EntryFeeForwarded(uint256 newAmount);

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    /// @notice Initialize UUPS proxy instance with existing faucet/raffle addresses.
    function initialize(address _owner, address _faucet, address _raffle) external initializer {
        __Ownable_init(_owner);
        __UUPSUpgradeable_init();
        __Pausable_init();
        __ReentrancyGuard_init();
        faucet = IFaucet(_faucet);
        raffle = IRaffle(_raffle);
    }

    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}

    /// @notice Forward a claim to the Faucet (no wallet connect).
    function claimFor(address recipient) external whenNotPaused nonReentrant {
        faucet.claimFor(recipient);
    }

    /// @notice Forward an entry (with value) to the Raffle.
    function enterRaffle() external payable whenNotPaused nonReentrant {
        raffle.enter{value: msg.value}();
    }

    // -------- Owner forwards (admin policy through coordinator) --------

    function setDailyAmount(uint256 newAmount) external onlyOwner {
        faucet.setDailyAmount(newAmount);
        emit DailyAmountForwarded(newAmount);
    }

    function setEntryFee(uint256 newAmount) external onlyOwner {
        raffle.setEntryFee(newAmount);
        emit EntryFeeForwarded(newAmount);
    }

    // -------- Views for UI convenience --------

    function lastClaimAt(address user) external view returns (uint256) {
        return faucet.lastClaimAt(user);
    }

    function currentRaffleId() external view returns (uint256) {
        return raffle.currentId();
    }

    function participantsOf(uint256 roundId) external view returns (address[] memory) {
        return raffle.participantsOf(roundId);
    }

    function faucetEth() external view returns (uint256) {
        return faucet.faucetBalance();
    }

    function canClaim(address user) external view returns (bool) {
        return faucet.canClaim(user);
    }

    function nextClaimAt(address user) external view returns (uint256) {
        return faucet.nextClaimAt(user);
    }

    function secondsUntilNextClaim(address user) external view returns (uint256) {
        return faucet.secondsUntilNextClaim(user);
    }

    function rafflePot() external view returns (uint256) {
        return raffle.pot();
    }

    function rafflePotOf(uint256 roundId) external view returns (uint256) {
        return raffle.potOf(roundId);
    }

    function participantCount(uint256 roundId) external view returns (uint256) {
        return raffle.participantCount(roundId);
    }

    function timeUntilDraw() external view returns (uint256) {
        return raffle.timeUntilDraw();
    }

    function isDrawReady() external view returns (bool) {
        return raffle.isDrawReady();
    }

    /// -------- Optional admin forwarders (only if DripJacket owns the contracts) --------

    function setBeneficiaryFaucet(address newBeneficiary) external onlyOwner {
        raffle.setBeneficiaryFaucet(newBeneficiary);
    }

    function pauseFaucet() external onlyOwner {
        faucet.pause();
    }

    function unpauseFaucet() external onlyOwner {
        faucet.unpause();
    }

    function pauseRaffle() external onlyOwner {
        raffle.pause();
    }

    function unpauseRaffle() external onlyOwner {
        raffle.unpause();
    }

    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    receive() external payable {}

    fallback() external payable {}
}
