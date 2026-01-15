// SPDX-License-Identifier: MIT
pragma solidity 0.8.27;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Burnable.sol";
import "@openzeppelin/contracts/access/Ownable2Step.sol";

/**
 * @title MawariToken
 * @dev ERC20 token optimized for use as a gas token in AnyTrust Orbit chains
 *
 * Requirements met:
 * - Standard ERC20 implementation (no rebasing, no transfer fees)
 * - No callbacks on transfer
 * - No reverts on zero-value transfers
 * - Only transferrable via calls to the token address itself
 * - No upgradeable components for security
 * - Gas optimized through careful state management
 */
contract MawariToken is ERC20, ERC20Burnable, Ownable2Step {
    uint256 public constant MAX_SUPPLY = 1_000_000_000 * 10 ** 18;

    error MaxSupplyExceeded();

    /**
     * @dev Constructor initializes the token with its name, symbol, and initial supply
     * @param name The name of the token
     * @param symbol The symbol of the token
     * @param initialSupply The initial amount of tokens to mint
     */
    constructor(string memory name, string memory symbol, uint256 initialSupply)
        ERC20(name, symbol)
        Ownable(msg.sender)
    {
        require(initialSupply <= MAX_SUPPLY, MaxSupplyExceeded());
        _mint(msg.sender, initialSupply);
    }

    /**
     * @dev Creates `amount` tokens and assigns them to `account`
     * Can only be called by the contract owner
     * @param account The address that will receive the minted tokens
     * @param amount The amount of tokens to mint
     */
    function mint(address account, uint256 amount) external onlyOwner {
        require(totalSupply() + amount <= MAX_SUPPLY, MaxSupplyExceeded());
        _mint(account, amount);
    }
}
