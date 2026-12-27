// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {IMDPicks} from "../src/IMDPicks.sol";

/// @dev Keeps all recipients in a closed actor set so every token is accounted for.
/// Both successful calls and expected failures are checked against the pre-call state.
contract IMDPicksHandler is Test {
    uint256 internal constant SUPPLY = 1_000_000_000 * 10 ** 18;
    IMDPicks public immutable token;
    address[4] public actors;

    // An independent ledger of requested movements, not values read back from the token.
    // Counting both sides of a self-transfer also checks that its net effect is zero.
    mapping(address => uint256) public credited;
    mapping(address => uint256) public debited;
    mapping(address => mapping(address => uint256)) public expectedAllowance;

    constructor(IMDPicks token_) {
        token = token_;
        actors[0] = makeAddr("invariant alice");
        actors[1] = makeAddr("invariant bob");
        actors[2] = makeAddr("invariant carol");
        actors[3] = makeAddr("invariant dave");
        credited[actors[0]] = SUPPLY;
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
        if (success) {
            assertTrue(abi.decode(result, (bool)));
            _recordTransfer(from, to, amount);
        } else {
            assertEq(
                result, abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, from, fromBefore, amount)
            );
        }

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
        expectedAllowance[owner][spender] = amount;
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
        if (success) {
            assertTrue(abi.decode(result, (bool)));
            _recordTransfer(from, to, amount);
            if (expectedAllowance[from][spender] != type(uint256).max) {
                expectedAllowance[from][spender] -= amount;
            }
        } else if (allowed < amount) {
            assertEq(
                result,
                abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, spender, allowed, amount)
            );
        } else {
            assertEq(
                result, abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, from, fromBefore, amount)
            );
        }

        uint256 allowanceAfter = invalid || allowed == type(uint256).max ? allowed : allowed - amount;
        assertEq(token.allowance(from, spender), allowanceAfter);
        if (invalid || from == to) {
            assertEq(token.balanceOf(from), fromBefore);
            assertEq(token.balanceOf(to), toBefore);
        } else {
            assertEq(token.balanceOf(from), fromBefore - amount);
            assertEq(token.balanceOf(to), toBefore + amount);
        }
    }

    /// @dev Exercise revocation, exact limits, and both sides of the infinite-allowance sentinel.
    function approveAtBoundary(uint256 ownerSeed, uint256 spenderSeed, uint8 mode) public {
        uint256[6] memory amounts = [
            uint256(0),
            1,
            token.balanceOf(actors[ownerSeed % actors.length]),
            SUPPLY,
            type(uint256).max - 1,
            type(uint256).max
        ];
        approve(ownerSeed, spenderSeed, amounts[mode % amounts.length]);
    }

    /// @dev Full-balance transfers exercise emptying and refilling accounts in arbitrary histories.
    function transferAll(uint256 fromSeed, uint256 toSeed) public {
        transfer(fromSeed, toSeed, token.balanceOf(actors[fromSeed % actors.length]), false);
    }

    /// @dev An entire available allowance can be spent, including when recipient == owner/spender.
    function spendAvailable(uint256 fromSeed, uint256 toSeed, uint256 spenderSeed) public {
        address from = actors[fromSeed % actors.length];
        uint256 balance = token.balanceOf(from);
        uint256 allowed = token.allowance(from, actors[spenderSeed % actors.length]);
        transferFrom(fromSeed, toSeed, spenderSeed, balance < allowed ? balance : allowed, false);
    }

    /// @dev Zero addresses must be rejected without changing any account or allowance.
    function rejectZeroAddress(uint256 ownerSeed, uint256 spenderSeed, uint256 rawAmount, uint8 operation) public {
        address owner = actors[ownerSeed % actors.length];
        address spender = actors[spenderSeed % actors.length];
        bytes memory data;
        bytes memory expected;
        address caller = owner;
        if (operation % 3 == 0) {
            data = abi.encodeCall(token.approve, (address(0), rawAmount));
            expected = abi.encodeWithSelector(IERC20Errors.ERC20InvalidSpender.selector, address(0));
        } else {
            uint256 limit = token.balanceOf(owner);
            if (operation % 3 == 2) {
                uint256 allowed = token.allowance(owner, spender);
                if (allowed < limit) limit = allowed;
                caller = spender;
                data = abi.encodeCall(token.transferFrom, (owner, address(0), bound(rawAmount, 0, limit)));
            } else {
                data = abi.encodeCall(token.transfer, (address(0), bound(rawAmount, 0, limit)));
            }
            expected = abi.encodeWithSelector(IERC20Errors.ERC20InvalidReceiver.selector, address(0));
        }

        vm.prank(caller);
        (bool success, bytes memory result) = address(token).call(data);
        assertFalse(success);
        assertEq(result, expected);
        // No ledger update: the global invariants check rollback for every actor and spender.
    }

    /// @dev Tokens remain transferable in both directions after any prior call sequence.
    function roundTrip(uint256 fromSeed, uint256 toSeed, uint256 rawAmount) public {
        uint256 fromIndex = fromSeed % actors.length;
        uint256 toIndex = (fromIndex + 1 + toSeed % (actors.length - 1)) % actors.length;
        uint256 beforeBalance = token.balanceOf(actors[fromIndex]);
        uint256 otherBefore = token.balanceOf(actors[toIndex]);
        uint256 amount = bound(rawAmount, 0, beforeBalance);
        transfer(fromIndex, toIndex, amount, false);
        transfer(toIndex, fromIndex, amount, false);
        assertEq(token.balanceOf(actors[fromIndex]), beforeBalance);
        assertEq(token.balanceOf(actors[toIndex]), otherBefore);
    }

    function _recordTransfer(address from, address to, uint256 amount) internal {
        debited[from] += amount;
        credited[to] += amount;
    }
}

/// forge-config: default.invariant.runs = 256
/// forge-config: default.invariant.depth = 64
contract IMDPicksInvariantTest is StdInvariant, Test {
    uint256 internal constant SUPPLY = 1_000_000_000 * 10 ** 18;
    IMDPicks internal token;
    IMDPicksHandler internal handler;

    function setUp() public {
        token = new IMDPicks();
        handler = new IMDPicksHandler(token);
        assertTrue(token.transfer(handler.actors(0), SUPPLY));

        targetContract(address(handler));
        bytes4[] memory selectors = new bytes4[](8);
        selectors[0] = IMDPicksHandler.transfer.selector;
        selectors[1] = IMDPicksHandler.approve.selector;
        selectors[2] = IMDPicksHandler.transferFrom.selector;
        selectors[3] = IMDPicksHandler.approveAtBoundary.selector;
        selectors[4] = IMDPicksHandler.transferAll.selector;
        selectors[5] = IMDPicksHandler.spendAvailable.selector;
        selectors[6] = IMDPicksHandler.rejectZeroAddress.selector;
        selectors[7] = IMDPicksHandler.roundTrip.selector;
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

    function invariant_individualBalancesAndAllowancesMatchHistory() public view {
        for (uint256 i; i < 4; ++i) {
            address owner = handler.actors(i);
            uint256 incoming = handler.credited(owner);
            uint256 outgoing = handler.debited(owner);
            assertGe(incoming, outgoing, "an actor spent tokens it never received");
            assertEq(token.balanceOf(owner), incoming - outgoing, "balance differs from requested transfers");
            assertEq(token.allowance(owner, address(0)), 0);
            assertEq(token.allowance(address(0), owner), 0);
            for (uint256 j; j < 4; ++j) {
                address spender = handler.actors(j);
                assertEq(
                    token.allowance(owner, spender),
                    handler.expectedAllowance(owner, spender),
                    "allowance differs from approvals and spending"
                );
            }
        }
        assertEq(token.name(), "IMDPicks");
        assertEq(token.symbol(), "PICKS");
        assertEq(token.decimals(), 18);
        assertEq(token.website(), "https://imdpicks.com");
    }

    /// @dev Pins a nonzero path through each handler as well as random sequence coverage.
    function test_handlerExercisesApprovalBoundariesAndFailedCallRollback() public {
        handler.approveAtBoundary(0, 1, 4); // maximum finite approval
        handler.transferFrom(0, 2, 1, 1, false);
        invariant_individualBalancesAndAllowancesMatchHistory();

        handler.approveAtBoundary(0, 1, 5); // infinite approval
        handler.rejectZeroAddress(0, 1, 1, 2);
        handler.spendAvailable(0, 2, 1);
        assertEq(token.balanceOf(handler.actors(2)), SUPPLY);
        handler.transfer(0, 2, 1, true); // no balance
        handler.transferFrom(0, 2, 1, 1, true); // unlimited allowance, no balance
        invariant_individualBalancesAndAllowancesMatchHistory();

        handler.transferAll(2, 0);
        handler.approve(0, 1, 7);
        handler.rejectZeroAddress(0, 1, 7, 2); // finite allowance must roll back
        handler.rejectZeroAddress(0, 1, 1, 0);
        handler.rejectZeroAddress(0, 1, 1, 1);
        handler.approveAtBoundary(0, 1, 0); // revocation
        handler.transferFrom(0, 2, 1, 1, true); // enough balance, no allowance
        handler.roundTrip(0, 0, SUPPLY);
        invariant_supplyIsFixedAndAllBalancesAreAccountedFor();
        invariant_individualBalancesAndAllowancesMatchHistory();
        assertEq(token.balanceOf(handler.actors(0)), SUPPLY);
    }
}
