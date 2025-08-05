// Layout of Contract:
// version
// imports
// errors
// interfaces, libraries, contracts
// Type declarations
// State variables
// Events
// Modifiers
// Functions

// Layout of Functions:
// constructor
// receive function (if exists)
// fallback function (if exists)
// external
// public
// internal
// private
// view & pure functions

// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {VRFConsumerBaseV2Plus} from "@chainlink/contracts/src/v0.8/vrf/dev/VRFConsumerBaseV2Plus.sol";
import {VRFV2PlusClient} from "@chainlink/contracts/src/v0.8/vrf/dev/libraries/VRFV2PlusClient.sol";

/**
 * @title Raffle
 * @dev A simple raffle contract
 */
contract Raffle is VRFConsumerBaseV2Plus {
    /* Errors */
    error Raffle_NoEnoughEther();
    error Raffle_UnOpenRaffle();
    error Raffle_NoUpKeepNeeded(
        uint256 balance,
        uint256 numPlayers,
        RaffleState state
    );

    /* Types */
    enum RaffleState {
        OPEN,
        CALCULATING
    }

    /* State variables */
    uint16 private constant requestConfirmations = 3;
    uint32 private constant numWords = 1;

    uint256 private immutable i_entranceFee;
    uint256 private immutable i_interval;
    bytes32 private immutable i_keyHash;
    uint256 private immutable i_subscriptionId;
    uint32 private immutable i_callbackGasLimit;

    address payable[] private s_players;
    uint256 private s_lastTime;
    RaffleState private s_state;
    address private s_recentWinner;

    /** events */
    event RaffleEntered(address indexed player, uint256 amount);
    event WinnerPicked(address indexed winner);
    event RequestRaffleWinner(uint256 indexed requestId);

    constructor(
        uint256 _entranceFee,
        uint256 interval,
        address vrfCoordinator,
        bytes32 keyHash,
        uint256 subscriptionId,
        uint32 callbackGasLimit
    ) VRFConsumerBaseV2Plus(vrfCoordinator) {
        i_entranceFee = _entranceFee;
        i_interval = interval;
        s_lastTime = block.timestamp;
        i_keyHash = keyHash;
        i_subscriptionId = subscriptionId;
        i_callbackGasLimit = callbackGasLimit;
        s_state = RaffleState.OPEN;
    }

    // 参与抽奖
    function enterRaffle() external payable {
        //require(msg.value >= i_entranceFee, "Raffle: Incorrect entrance fee");
        if (msg.value < i_entranceFee) {
            revert Raffle_NoEnoughEther();
        }
        if (s_state != RaffleState.OPEN) {
            revert Raffle_UnOpenRaffle();
        }
        s_players.push(payable(msg.sender));
        emit RaffleEntered(msg.sender, msg.value);
    }

    function checkUpkeep(
        bytes memory /* checkData */
    ) public view returns (bool upkeepNeeded, bytes memory /* performData */) {
        bool timePassed = (block.timestamp - s_lastTime) >= i_interval;
        bool isOpen = s_state == RaffleState.OPEN;
        bool hasBalance = address(this).balance >= 0;
        bool hasPlayers = s_players.length > 0;
        upkeepNeeded = timePassed && isOpen && hasBalance && hasPlayers;
        return (upkeepNeeded, "");
    }

    // 1.get random number
    // 2.use the random number to select a winner
    // 3.be automatically called
    function performUpkeep(bytes calldata /* performData */) external {
        (bool upKeepNeeded, ) = checkUpkeep("");
        if (!upKeepNeeded) {
            revert Raffle_NoUpKeepNeeded(
                address(this).balance,
                s_players.length,
                s_state
            );
        }
        s_state = RaffleState.CALCULATING;
        VRFV2PlusClient.RandomWordsRequest memory request = VRFV2PlusClient
            .RandomWordsRequest({
                keyHash: i_keyHash,
                subId: i_subscriptionId,
                requestConfirmations: requestConfirmations,
                callbackGasLimit: i_callbackGasLimit,
                numWords: numWords,
                extraArgs: VRFV2PlusClient._argsToBytes(
                    // Set nativePayment to true to pay for VRF requests with Sepolia ETH instead of LINK
                    VRFV2PlusClient.ExtraArgsV1({nativePayment: false})
                )
            });
        uint256 requestId = s_vrfCoordinator.requestRandomWords(request);
        emit RequestRaffleWinner(requestId);
    }

    function fulfillRandomWords(
        uint256 /**requestId*/,
        uint256[] calldata randomWords
    ) internal virtual override {
        // select a winner
        uint256 winnerIndex = randomWords[0] % s_players.length;
        address payable winner = s_players[winnerIndex];

        s_recentWinner = winner;
        s_state = RaffleState.OPEN;
        s_players = new address payable[](0);
        s_lastTime = block.timestamp;
        // transfer the balance to the winner
        (bool success, ) = winner.call{value: address(this).balance}("");
        if (!success) {
            revert("Raffle: Transfer failed");
        }
        emit WinnerPicked(winner);
    }

    function getEntranceFee() external view returns (uint256) {
        return i_entranceFee;
    }

    function getState() external view returns (RaffleState) {
        return s_state;
    }

    function getPlayer(uint256 index) external view returns (address) {
        return s_players[index];
    }

    function getLastTime() external view returns (uint256) {
        return s_lastTime;
    }

    function getRecentWinner() external view returns (address) {
        return s_recentWinner;
    }
}
