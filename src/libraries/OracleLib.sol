// SPDX-License-Identifier: MIT

pragma solidity ^0.8.20;

import {AggregatorV3Interface} from "@chainlink/contracts/src/v0.8/interfaces/AggregatorV3Interface.sol";

/**
 *     @title OracleLib
 *     @author Samir Ben Bouker
 *     @notice This library is used to check the Chainlink Oracle for stale data
 *     If a price is stale, the function will revert, and render the DSCEngine unusable
 *
 *     We want the DSCEnigne to freeze if prices become stale
 *
 *     So if the Chainlink network explodes and you have a lot of money locked in the protocol...
 */
library OracleLib {
    error OracleLib__StalePrice();

    // !!!!!hardcoded not use in real scenario!!!!!
    uint256 private constant TIMEOUT = 3 hours;

    function stalePriceCheckLatestRoundData(AggregatorV3Interface priceFeed)
        public
        view
        returns (uint80, int256, uint256, uint256, uint80)
    {
        (uint80 roundId, int256 answer, uint256 startedAt, uint256 updatedAt, uint80 answeredInRound) =
            priceFeed.latestRoundData();

        uint256 secondsSince = block.timestamp - updatedAt;
        if(secondsSince > TIMEOUT) {
            revert OracleLib__StalePrice();
        }

        return (roundId, answer, startedAt, updatedAt, answeredInRound);
    }
}
