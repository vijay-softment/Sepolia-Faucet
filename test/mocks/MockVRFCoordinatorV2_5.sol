// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

interface IRaffleLike {
    function rawFulfillRandomWords(uint256 requestId, uint256[] calldata randomWords) external;
}

contract MockVRFCoordinatorV2_5 {
    address public raffle;
    uint256 public nextRequestId = 1;

    function setRaffle(address r) external {
        raffle = r;
    }

    function requestRandomWords(bytes32, uint256, uint16, uint32, uint32) external returns (uint256 requestId) {
        // This matches the coordinator’s interface signature;
        // we only return an id. The test later calls fulfill(...)
        requestId = nextRequestId++;
    }

    function fulfill(uint256 requestId, uint256[] calldata words) external {
        IRaffleLike(raffle).rawFulfillRandomWords(requestId, words);
    }
}
