// SPDX-License-Identifier: MIT

pragma solidity ^0.8.18;

import {ERC20Burnable, ERC20} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Burnable.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title DecentralizedStableCoin
 * @author Samir Ben Bouker
 * Collateral: Exogenous (ETH & BTC)
 * Minting: Algorithmic
 * Relative Stablitiy: Pegged to USD
 *
 * This is the contract meant to be governed by DSCEngine. This contract is just the ERC20 implementation of our stablecoin system
 */
contract DecentralizedStableCoin is ERC20Burnable, Ownable {
    error DecentralizedStableCoin__MustBeMoreThanZero();
    error DecentralizedStableCoin__BurnAmountExceedsBalance();
    error DecentralizedStableCoin__NotZeroAddress();

    modifier amountMoreThanZero(uint256 _amount) {
        _amountMoreThanZero(_amount);
        _;
    }

    constructor() ERC20("DecentralizedStaleCoin", "DSC") Ownable(msg.sender) {}

    function burn(uint256 _amount) public override onlyOwner amountMoreThanZero(_amount) {
        uint256 balance = balanceOf(msg.sender);

        if (balance < _amount) {
            revert DecentralizedStableCoin__MustBeMoreThanZero();
        }

        super.burn(_amount);
    }

    function mint(address _to, uint256 _amount) external onlyOwner amountMoreThanZero(_amount) returns (bool) {
        if (_to == address(0)) {
            revert DecentralizedStableCoin__NotZeroAddress();
        }

        _mint(_to, _amount);
        return true;
    }

    /**
     * INTERNAL FUNCTIONS
     */
    function _amountMoreThanZero(uint256 _amount) internal pure {
        if (_amount <= 0) {
            revert DecentralizedStableCoin__MustBeMoreThanZero();
        }
    }
}
