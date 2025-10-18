// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {PausableUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import {ReentrancyGuardUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";

/// @title Sepolia Eth Faucet
/// @notice Upgradable faucet that lets anyone trigger a daily ETH drip to a specified recipient without wallet connection.
/// @dev UUPS upgradeable (Ownable) + Pausable + ReentrancyGuard. Uses a per-recipient 24h cooldown.
contract Faucet is
    Initializable,
    UUPSUpgradeable,
    OwnableUpgradeable,
    PausableUpgradeable,
    ReentrancyGuardUpgradeable
{
    /* -------------------------------- State Variables ------------------------------- */

    mapping(address => uint256) private _lastClaimAt;
    uint256 public dailyAmount;
    uint256 public constant DURATION = 1 days;
    mapping(address => uint256) public contributer;
    /* ---------------------------------- Events --------------------------------- */

    event Claimed(address indexed recipient, uint256 amount, uint256 timestamp);
    event DailyAmountUpdated(uint256 oldAmount, uint256 newAmount);

    /* --------------------------------- Errors --------------------------------- */
    error InvalidRecipient();
    error AlreadyClaimed(uint256 when);
    error InsufficientFaucetBalance();
    error TransferFailed();
    error WithdrawFail();

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    function initialize(uint256 _dailyAmount, address _owner) external initializer {
        __Ownable_init(_owner);
        __UUPSUpgradeable_init();
        __Pausable_init();
        __ReentrancyGuard_init();
        dailyAmount = _dailyAmount;
    }

    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}

    /// @notice Claim to any address (user types a wallet; caller can be anyone)
    function claimFor(address recipient) external nonReentrant whenNotPaused {
        require(recipient != address(0), InvalidRecipient());
        uint256 last = _lastClaimAt[recipient];

        require(block.timestamp >= last + DURATION, AlreadyClaimed(last));
        require(address(this).balance >= dailyAmount, InsufficientFaucetBalance());

        // Effects
        _lastClaimAt[recipient] = block.timestamp;

        // Interactions
        (bool ok,) = payable(recipient).call{value: dailyAmount}("");
        require(ok, TransferFailed());

        emit Claimed(recipient, dailyAmount, block.timestamp);
    }

    function lastClaimAt(address recipient) external view returns (uint256) {
        return _lastClaimAt[recipient];
    }

    function setDailyAmount(uint256 newAmount) external onlyOwner {
        emit DailyAmountUpdated(dailyAmount, newAmount);
        dailyAmount = newAmount;
    }

    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    function tip() public payable {
        contributer[msg.sender] += msg.value;
    }

    /// @notice Current ETH balance held by the faucet.
    function faucetBalance() external view returns (uint256) {
        return address(this).balance;
    }

    /// @notice How much an address has tipped to the faucet.
    function contributorOf(address user) external view returns (uint256) {
        return contributer[user];
    }

    /// @notice Returns true if `user` can claim right now.
    function canClaim(address user) external view returns (bool) {
        return block.timestamp >= _lastClaimAt[user] + DURATION && address(this).balance >= dailyAmount
            && user != address(0);
    }

    /// @notice Next timestamp when `user` can claim again (0 if never claimed).
    function nextClaimAt(address user) external view returns (uint256) {
        uint256 last = _lastClaimAt[user];
        if (last == 0) return 0;
        return last + DURATION;
    }

    /// @notice Seconds left until `user` can claim again (0 if already eligible).
    function secondsUntilNextClaim(address user) external view returns (uint256) {
        uint256 last = _lastClaimAt[user];
        uint256 next = last + DURATION;
        if (block.timestamp >= next) return 0;
        return next - block.timestamp;
    }

    /// @notice (Optional) Owner can withdraw faucet funds (e.g., to refill the raffle or migrate).
    function withdraw(address payable to, uint256 amount) external onlyOwner {
        require(to != address(0), "to=0");
        (bool ok,) = to.call{value: amount}("");
        require(ok, WithdrawFail());
    }

    receive() external payable {
        tip();
    }
}
