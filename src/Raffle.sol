// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {PausableUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import {ReentrancyGuardUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";

/// @title Weekly Raffle (Upgradeable)
/// @notice Per-round pot raffle with 0.1 ETH entry, weekly draw via Chainlink Automation + VRF.
/// @dev UUPS (Ownable) + Pausable + ReentrancyGuard. 90% prize to winner; 10% auto-sent to faucet beneficiary.

/// -------------------- Chainlink Automation (Keepers) minimal interface --------------------
interface IAutomationCompatible {
    function checkUpkeep(
        bytes calldata checkData
    ) external view returns (bool upkeepNeeded, bytes memory performData);

    function performUpkeep(bytes calldata performData) external;
}

/// -------------------- Chainlink VRF v2.5 minimal interfaces --------------------
interface VRFCoordinatorV2_5Interface {
    function requestRandomWords(
        bytes32 keyHash,
        uint256 subId,
        uint16 minimumRequestConfirmations,
        uint32 callbackGasLimit,
        uint32 numWords
    ) external returns (uint256 requestId);
}

abstract contract VRFConsumerBaseV2_5 {
    address private immutable _coordinator;

    /* ---------------------------------- Errors --------------------------------- */
    error OnlyCoordinator();
    error EntryAmountIsLow(uint256 entryAmount);
    error OutdatedRound();
    error AlreadyDrawn(address winner);
    error NoParticipants();
    error PotIsEmpty();
    error WinningPrizeSendFailed();
    error TransferToFaucetFailed();
    error DrawPending();
    error AlreadyEntered();
    error ZeroValue();

    constructor(address coordinator) {
        _coordinator = coordinator;
    }

    function rawFulfillRandomWords(
        uint256 requestId,
        uint256[] memory randomWords
    ) external {
        if (msg.sender != _coordinator) revert OnlyCoordinator();
        fulfillRandomWords(requestId, randomWords);
    }

    function fulfillRandomWords(
        uint256 requestId,
        uint256[] memory randomWords
    ) internal virtual;
}

contract Raffle is
    Initializable,
    UUPSUpgradeable,
    OwnableUpgradeable,
    PausableUpgradeable,
    ReentrancyGuardUpgradeable,
    VRFConsumerBaseV2_5,
    IAutomationCompatible
{
    // ----- ECONOMICS -----
    uint256 public entryFee = 0.1 ether;
    uint256 public constant DRAW_INTERVAL = 1 days;
    uint256 public constant WINNER_SHARE_BPS = 9000; // 90%
    uint256 public constant BPS_DENOM = 10000;

    // ----- VRF CONFIG -----
    VRFCoordinatorV2_5Interface public coordinator;
    bytes32 public keyHash;
    uint256 public vrfSubscriptionId;
    uint32 public callbackGasLimit;
    uint16 public requestConfirmations;
    uint32 public numWords; // >= 1

    // ----- STATE -----
    struct RaffleRound {
        uint256 id;
        uint64 startTime;
        uint64 endTime; // set on draw
        bool drawn;
        address winner;
        uint256 prize; // winner prize (90% of pot)
        uint256 totalEntries;
    }

    uint256 public currentId;
    mapping(uint256 roundID => address[]) public _participants; // per-round list
    mapping(uint256 roundID => uint256 amount) public potWei; // per-round pot
    mapping(uint256 roundID => RaffleRound) public rounds;
    mapping(uint256 => uint256) public _reqToRound; // VRF requestId -> roundId
    mapping(uint256 => mapping(address => bool)) private _hasEntered;
    /// @notice sepolia faucet gets 10% remainder automatically
    address public beneficiaryFaucet;

    event Entered(uint256 indexed roundId, address indexed participant);
    event DrawRequested(uint256 indexed roundId, uint256 indexed requestId);
    event WinnerPicked(
        uint256 indexed roundId,
        address indexed winner,
        uint256 prize,
        uint256 pot,
        uint256 timestamp
    );

    event PotFunded(
        uint256 indexed roundId,
        address indexed from,
        uint256 amount
    );

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor(address _coordinator) VRFConsumerBaseV2_5(_coordinator) {
        _disableInitializers();
    }

    function initialize(
        address _owner,
        address _beneficiaryFaucet,
        address _coordinatorAddr,
        bytes32 _keyHash,
        uint256 _subId,
        uint32 _callbackGasLimit,
        uint16 _reqConfs,
        uint32 _numWords
    ) external initializer {
        __Ownable_init(_owner);
        __UUPSUpgradeable_init();
        __Pausable_init();
        __ReentrancyGuard_init();

        coordinator = VRFCoordinatorV2_5Interface(_coordinatorAddr);
        keyHash = _keyHash;
        vrfSubscriptionId = _subId;
        callbackGasLimit = _callbackGasLimit;
        requestConfirmations = _reqConfs;
        numWords = _numWords == 0 ? 1 : _numWords;

        beneficiaryFaucet = _beneficiaryFaucet;

        // init round 1
        currentId = 1;
        rounds[currentId] = RaffleRound({
            id: currentId,
            startTime: uint64(block.timestamp),
            endTime: 0,
            drawn: false,
            winner: address(0),
            prize: 0,
            totalEntries: 0
        });
    }

    function fundCurrentPot() external payable {
        if (msg.value == 0) revert ZeroValue();
        potWei[currentId] += msg.value;
        emit PotFunded(currentId, msg.sender, msg.value);
    }

    function _authorizeUpgrade(
        address newImplementation
    ) internal override onlyOwner {}

    // ----- USER -----
    function enter() external payable nonReentrant whenNotPaused {
        require(msg.value == entryFee, EntryAmountIsLow(entryFee));
        RaffleRound storage r = rounds[currentId];
        require(!r.drawn, AlreadyDrawn(r.winner));
        require(block.timestamp < r.startTime + DRAW_INTERVAL, DrawPending());
        require(!_hasEntered[currentId][msg.sender], AlreadyEntered());

        _participants[currentId].push(msg.sender);
        r.totalEntries += 1;
        potWei[currentId] += msg.value;
        _hasEntered[currentId][msg.sender] = true;

        emit Entered(currentId, msg.sender);
    }

    function participantsOf(
        uint256 roundId
    ) external view returns (address[] memory) {
        return _participants[roundId];
    }

    // ----- AUTOMATION (KEEPERS) -----
    // - Encodes roundId in performData for clarity; callers can pass empty checkData.
    function checkUpkeep(
        bytes calldata
    )
        external
        view
        override
        returns (bool upkeepNeeded, bytes memory performData)
    {
        RaffleRound storage r = rounds[currentId];
        bool ready = (!r.drawn) &&
            (block.timestamp >= r.startTime + DRAW_INTERVAL) &&
            (_participants[currentId].length > 0) &&
            (potWei[currentId] > 0);
        if (ready) {
            upkeepNeeded = true;
            performData = abi.encode(currentId);
        } else {
            upkeepNeeded = false;
            performData = "";
        }
    }

    function performUpkeep(
        bytes calldata performData
    ) external override whenNotPaused {
        uint256 roundId = currentId;
        if (performData.length == 32) {
            roundId = abi.decode(performData, (uint256));
        }
        // Guard that we're drawing the active round only
        require(roundId == currentId, OutdatedRound());
        RaffleRound storage r = rounds[roundId];
        require(!r.drawn, AlreadyDrawn(r.winner));
        require(block.timestamp >= r.startTime + DRAW_INTERVAL, DrawPending());
        require(
            _participants[roundId].length > 0 && potWei[roundId] > 0,
            NoParticipants()
        );

        uint256 reqId = coordinator.requestRandomWords(
            keyHash,
            vrfSubscriptionId,
            requestConfirmations,
            callbackGasLimit,
            numWords
        );
        _reqToRound[reqId] = roundId;
        emit DrawRequested(roundId, reqId);
    }

    // ----- VRF CALLBACK -----
    function fulfillRandomWords(
        uint256 requestId,
        uint256[] memory randomWords
    ) internal override {
        uint256 roundId = _reqToRound[requestId];
        RaffleRound storage r = rounds[roundId];
        if (r.drawn) return; // idempotent

        address[] memory plist = _participants[roundId];
        require(plist.length > 0, NoParticipants());
        uint256 potAmount = potWei[roundId];
        require(potAmount > 0, PotIsEmpty());

        uint256 winnerIndex = randomWords[0] % plist.length;
        address winner = plist[winnerIndex];

        uint256 prize = (potAmount * WINNER_SHARE_BPS) / BPS_DENOM; // 90%
        uint256 remainder = potAmount - prize; // 10%

        // Effects
        r.drawn = true;
        r.endTime = uint64(block.timestamp);
        r.winner = winner;
        r.prize = prize;
        potWei[roundId] = 0; // consume pot

        // Interactions
        (bool ok1, ) = payable(winner).call{value: prize}("");
        require(ok1, WinningPrizeSendFailed());
        if (remainder > 0 && beneficiaryFaucet != address(0)) {
            (bool ok2, ) = payable(beneficiaryFaucet).call{value: remainder}(
                ""
            );
            require(ok2, TransferToFaucetFailed());
        }

        emit WinnerPicked(roundId, winner, prize, potAmount, block.timestamp);

        // start next round
        currentId += 1;
        rounds[currentId] = RaffleRound({
            id: currentId,
            startTime: uint64(block.timestamp),
            endTime: 0,
            drawn: false,
            winner: address(0),
            prize: 0,
            totalEntries: 0
        });
    }

    /// @notice Current pot in wei for the active round.
    function pot() external view returns (uint256) {
        return potWei[currentId];
    }

    /// @notice Pot for any round.
    function potOf(uint256 roundId) external view returns (uint256) {
        return potWei[roundId];
    }

    /// @notice Number of participants in a given round.
    function participantCount(uint256 roundId) external view returns (uint256) {
        return _participants[roundId].length;
    }

    /// @notice Participants in the current round.
    function currentParticipants() external view returns (address[] memory) {
        return _participants[currentId];
    }

    /// @notice Seconds left until a draw can be requested (0 if ready/past).
    function timeUntilDraw() external view returns (uint256) {
        RaffleRound storage r = rounds[currentId];
        uint256 readyAt = uint256(r.startTime) + DRAW_INTERVAL;
        if (block.timestamp >= readyAt) return 0;
        return readyAt - block.timestamp;
    }

    /// @notice True when Automation should be able to draw (same conditions as checkUpkeep).
    function isDrawReady() external view returns (bool) {
        RaffleRound storage r = rounds[currentId];
        return
            (!r.drawn) &&
            (block.timestamp >= r.startTime + DRAW_INTERVAL) &&
            (_participants[currentId].length > 0) &&
            (potWei[currentId] > 0);
    }

    /// @notice Returns a round struct in a single call (useful for indexers/UIs).
    function getRound(
        uint256 roundId
    )
        external
        view
        returns (
            uint256 id,
            uint64 startTime,
            uint64 endTime,
            bool drawn,
            address winner,
            uint256 prize,
            uint256 totalEntries
        )
    {
        RaffleRound storage r = rounds[roundId];
        return (
            r.id,
            r.startTime,
            r.endTime,
            r.drawn,
            r.winner,
            r.prize,
            r.totalEntries
        );
    }

    /// -------- Owner ops --------

    /// @notice Update the faucet beneficiary that receives 10% remainder.
    function setBeneficiaryFaucet(address newBeneficiary) external onlyOwner {
        beneficiaryFaucet = newBeneficiary;
    }

    function setEntryFee(uint256 newAmount) external onlyOwner {
        entryFee = newAmount;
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
