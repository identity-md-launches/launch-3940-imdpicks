// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {IMDPicks} from "../src/IMDPicks.sol";

/// @dev Keeps all recipients in a closed actor set so every token is accounted for.
/// Both successful calls and expected failures are checked against the pre-call state.
contract IMDPicksHandler is Test {
    IMDPicks public immutable token;
    address[4] public actors;

    constructor(IMDPicks token_) {
        token = token_;
        actors[0] = makeAddr("invariant alice");
        actors[1] = makeAddr("invariant bob");
        actors[2] = makeAddr("invariant carol");
        actors[3] = makeAddr("invariant dave");
    }

    function transfer(uint256 fromSeed, uint256 toSeed, uint256 rawAmount, bool invalid) public {
        address from = actors[fromSeed % actors.length];
        address to = actors[toSeed % actors.length];
        uint256 fromBefore = token.balanceOf(from);
        uint256 toBefore = token.balanceOf(to);
        uint256 amount = invalid ? fromBefore + 1 : bound(rawAmount, 0, fromBefore);

        vm.prank(from);
        (bool success, bytes memory result) = address(token).call(abi.encodeCall(token.transfer, (to, amount)));
        assertEq(success, !invalid);
        if (success) assertTrue(abi.decode(result, (bool)));

        if (invalid || from == to) {
            assertEq(token.balanceOf(from), fromBefore);
            assertEq(token.balanceOf(to), toBefore);
        } else {
            assertEq(token.balanceOf(from), fromBefore - amount);
            assertEq(token.balanceOf(to), toBefore + amount);
        }
    }

    function approve(uint256 ownerSeed, uint256 spenderSeed, uint256 amount) public {
        address owner = actors[ownerSeed % actors.length];
        address spender = actors[spenderSeed % actors.length];
        uint256 balanceBefore = token.balanceOf(owner);
        vm.prank(owner);
        assertTrue(token.approve(spender, amount));
        assertEq(token.allowance(owner, spender), amount);
        assertEq(token.balanceOf(owner), balanceBefore);
    }

    function transferFrom(uint256 fromSeed, uint256 toSeed, uint256 spenderSeed, uint256 rawAmount, bool invalid)
        public
    {
        address from = actors[fromSeed % actors.length];
        address to = actors[toSeed % actors.length];
        address spender = actors[spenderSeed % actors.length];
        uint256 fromBefore = token.balanceOf(from);
        uint256 toBefore = token.balanceOf(to);
        uint256 allowed = token.allowance(from, spender);
        uint256 limit = fromBefore < allowed ? fromBefore : allowed;
        uint256 amount = invalid ? limit + 1 : bound(rawAmount, 0, limit);

        vm.prank(spender);
        (bool success, bytes memory result) =
            address(token).call(abi.encodeCall(token.transferFrom, (from, to, amount)));
        assertEq(success, !invalid);
        if (success) assertTrue(abi.decode(result, (bool)));

        uint256 expectedAllowance = invalid || allowed == type(uint256).max ? allowed : allowed - amount;
        assertEq(token.allowance(from, spender), expectedAllowance);
        if (invalid || from == to) {
            assertEq(token.balanceOf(from), fromBefore);
            assertEq(token.balanceOf(to), toBefore);
        } else {
            assertEq(token.balanceOf(from), fromBefore - amount);
            assertEq(token.balanceOf(to), toBefore + amount);
        }
    }
}

contract IMDPicksInvariantTest is StdInvariant, Test {
    uint256 internal constant SUPPLY = 1_000_000_000 * 10 ** 18;
    IMDPicks internal token;
    IMDPicksHandler internal handler;

    function setUp() public {
        token = new IMDPicks();
        handler = new IMDPicksHandler(token);
        assertTrue(token.transfer(handler.actors(0), SUPPLY));

        targetContract(address(handler));
        bytes4[] memory selectors = new bytes4[](3);
        selectors[0] = IMDPicksHandler.transfer.selector;
        selectors[1] = IMDPicksHandler.approve.selector;
        selectors[2] = IMDPicksHandler.transferFrom.selector;
        targetSelector(FuzzSelector({addr: address(handler), selectors: selectors}));
    }

    function invariant_supplyIsFixedAndAllBalancesAreAccountedFor() public view {
        uint256 accounted;
        for (uint256 i; i < 4; ++i) {
            accounted += token.balanceOf(handler.actors(i));
        }
        assertEq(accounted, SUPPLY);
        assertEq(token.totalSupply(), SUPPLY);
        assertEq(token.balanceOf(address(0)), 0);
        assertEq(token.balanceOf(address(token)), 0);
        assertEq(token.balanceOf(address(this)), 0);
        assertEq(token.balanceOf(address(handler)), 0);
    }
}
