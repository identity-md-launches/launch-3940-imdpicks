// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/// @title IMDPicks (PICKS)
/// @notice A fixed-supply ERC-20 for https://imdpicks.com.
/// @dev The immediate deployer receives the entire supply. There are no administrative powers.
contract IMDPicks is ERC20 {
    /// @notice One billion PICKS, expressed in the token's 18-decimal base units.
    uint256 public constant INITIAL_SUPPLY = 1_000_000_000 * 10 ** 18;

    /// @notice Project website; informational metadata, never called by the token.
    string public constant website = "https://imdpicks.com";

    /// @dev On the intended launch, msg.sender is the launch factory, not the transaction origin.
    constructor() ERC20("IMDPicks", "PICKS") {
        _mint(msg.sender, INITIAL_SUPPLY);
    }
}
