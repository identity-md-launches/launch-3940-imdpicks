// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {IMDPicks} from "../src/IMDPicks.sol";

/// @dev Complements the original suite with allowance lifecycles and boundary failures.
/// forge-config: default.fuzz.runs = 1024
contract IMDPicksEdgesTest is Test {
    uint256 internal constant SUPPLY = 1_000_000_000 * 10 ** 18;
    IMDPicks internal token;
    address internal alice;
    address internal bob;
    address internal spender;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    function setUp() public {
        token = new IMDPicks();
        alice = makeAddr("edges alice");
        bob = makeAddr("edges bob");
        spender = makeAddr("edges spender");
    }

    function test_zeroSpenderApprovalRejectsZeroAndMaximumAmounts() public {
        assertTrue(token.approve(spender, 7));
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidSpender.selector, address(0)));
        token.approve(address(0), 0);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidSpender.selector, address(0)));
        token.approve(address(0), type(uint256).max);
        assertEq(token.allowance(address(this), address(0)), 0);
        assertEq(token.allowance(address(this), spender), 7);
        assertEq(token.balanceOf(address(this)), SUPPLY);
    }

    function test_zeroSenderCannotTransferOrApproveEvenZero() public {
        // Defensive API checks; a real transaction cannot originate at the zero address.
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidSender.selector, address(0)));
        vm.prank(address(0));
        token.transfer(alice, 0);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidApprover.selector, address(0)));
        vm.prank(address(0));
        token.approve(spender, 0);
        assertEq(token.balanceOf(alice), 0);
        assertEq(token.allowance(address(0), spender), 0);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function test_ownerCallingTransferFromStillNeedsSelfApproval() public {
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, address(this), 0, 1));
        token.transferFrom(address(this), alice, 1);
        assertTrue(token.approve(address(this), 1));
        assertTrue(token.transferFrom(address(this), alice, 1));
        assertEq(token.allowance(address(this), address(this)), 0);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, address(this), 0, 1));
        token.transferFrom(address(this), alice, 1);
        assertEq(token.balanceOf(alice), 1);
        assertEq(token.balanceOf(address(this)), SUPPLY - 1);
    }

    function test_spenderMayBeRecipientWithoutChangingAnotherSpendersAllowance() public {
        assertTrue(token.approve(spender, 2));
        assertTrue(token.approve(bob, 3));
        vm.expectEmit(true, true, false, true, address(token));
        emit Transfer(address(this), spender, 2);
        vm.prank(spender);
        assertTrue(token.transferFrom(address(this), spender, 2));
        assertEq(token.balanceOf(spender), 2);
        assertEq(token.balanceOf(address(this)), SUPPLY - 2);
        assertEq(token.allowance(address(this), spender), 0);
        assertEq(token.allowance(address(this), bob), 3);
        // Receiving tokens does not also receive the sender's approvals.
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, bob, 0, 1));
        vm.prank(bob);
        token.transferFrom(spender, alice, 1);
        assertEq(token.balanceOf(spender), 2);
        assertEq(token.balanceOf(alice), 0);
    }

    function test_ownerSpenderAndRecipientMayAllBeTheSame() public {
        assertTrue(token.approve(address(this), SUPPLY));
        vm.expectEmit(true, true, false, true, address(token));
        emit Transfer(address(this), address(this), SUPPLY);
        assertTrue(token.transferFrom(address(this), address(this), SUPPLY));
        assertEq(token.balanceOf(address(this)), SUPPLY);
        assertEq(token.allowance(address(this), address(this)), 0);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function test_maximumFiniteAllowanceIsNotInfinite() public {
        assertTrue(token.approve(spender, type(uint256).max - 1));
        vm.prank(spender);
        assertTrue(token.transferFrom(address(this), alice, 1));
        assertEq(token.allowance(address(this), spender), type(uint256).max - 2);
        assertEq(token.balanceOf(alice), 1);
        assertEq(token.balanceOf(address(this)), SUPPLY - 1);
    }

    function test_infiniteApprovalCanBeReplacedWithFiniteApprovalAndRevoked() public {
        assertTrue(token.approve(spender, type(uint256).max));
        vm.prank(spender);
        assertTrue(token.transferFrom(address(this), alice, 1));
        assertEq(token.allowance(address(this), spender), type(uint256).max);

        vm.expectEmit(true, true, false, true, address(token));
        emit Approval(address(this), spender, 2);
        assertTrue(token.approve(spender, 2));
        vm.prank(spender);
        assertTrue(token.transferFrom(address(this), alice, 1));
        assertEq(token.allowance(address(this), spender), 1);

        vm.expectEmit(true, true, false, true, address(token));
        emit Approval(address(this), spender, 0);
        assertTrue(token.approve(spender, 0));
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, spender, 0, 1));
        vm.prank(spender);
        token.transferFrom(address(this), alice, 1);
        assertEq(token.balanceOf(alice), 2);
        assertEq(token.balanceOf(address(this)), SUPPLY - 2);
        assertEq(token.allowance(address(this), spender), 0);
    }

    function test_repeatingAnApprovalDoesNotAccumulatePermission() public {
        assertTrue(token.approve(spender, 5));
        vm.expectEmit(true, true, false, true, address(token));
        emit Approval(address(this), spender, 5);
        assertTrue(token.approve(spender, 5));
        assertEq(token.allowance(address(this), spender), 5);
        vm.prank(spender);
        assertTrue(token.transferFrom(address(this), alice, 5));
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, spender, 0, 1));
        vm.prank(spender);
        token.transferFrom(address(this), alice, 1);
        assertEq(token.balanceOf(alice), 5);
        assertEq(token.allowance(address(this), spender), 0);
    }

    function test_maximumAmountsFailAsBalanceErrorsAndRestoreAllowance() public {
        uint256 maximum = type(uint256).max;
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, address(this), SUPPLY, maximum)
        );
        token.transfer(alice, maximum);

        assertTrue(token.approve(spender, maximum));
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, address(this), SUPPLY, maximum)
        );
        vm.prank(spender);
        token.transferFrom(address(this), alice, maximum);
        assertEq(token.allowance(address(this), spender), maximum);

        assertTrue(token.approve(spender, maximum - 1));
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, address(this), SUPPLY, maximum - 1)
        );
        vm.prank(spender);
        token.transferFrom(address(this), alice, maximum - 1);
        assertEq(token.allowance(address(this), spender), maximum - 1);
        assertEq(token.balanceOf(address(this)), SUPPLY);
        assertEq(token.balanceOf(alice), 0);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function test_zeroTransferFromToZeroRejectsFiniteAndInfiniteApprovals() public {
        assertTrue(token.approve(spender, 1));
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidReceiver.selector, address(0)));
        vm.prank(spender);
        token.transferFrom(address(this), address(0), 0);
        assertEq(token.allowance(address(this), spender), 1);

        assertTrue(token.approve(spender, type(uint256).max));
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidReceiver.selector, address(0)));
        vm.prank(spender);
        token.transferFrom(address(this), address(0), 0);
        assertEq(token.allowance(address(this), spender), type(uint256).max);
        assertEq(token.balanceOf(address(this)), SUPPLY);
        assertEq(token.balanceOf(address(0)), 0);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function test_multipleSpendersCannotCollectMoreThanTheOwnersBalance() public {
        assertTrue(token.approve(spender, SUPPLY));
        assertTrue(token.approve(bob, SUPPLY));
        vm.prank(spender);
        assertTrue(token.transferFrom(address(this), alice, SUPPLY));
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, address(this), 0, 1));
        vm.prank(bob);
        token.transferFrom(address(this), bob, 1);
        assertEq(token.allowance(address(this), bob), SUPPLY);
        assertEq(token.balanceOf(alice), SUPPLY);
        assertEq(token.balanceOf(bob), 0);

        // A failed spend must not consume approval: it remains usable when the holder is refilled.
        vm.prank(alice);
        assertTrue(token.transfer(address(this), SUPPLY));
        vm.prank(bob);
        assertTrue(token.transferFrom(address(this), bob, SUPPLY));
        assertEq(token.allowance(address(this), bob), 0);
        assertEq(token.balanceOf(bob), SUPPLY);
        assertEq(token.balanceOf(address(this)), 0);
        assertEq(token.balanceOf(alice), 0);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function testFuzz_insufficientFiniteAllowanceLeavesAllStateUntouched(uint256 rawApproval, uint256 rawSpend) public {
        uint256 approved = bound(rawApproval, 0, SUPPLY - 1);
        uint256 amount = bound(rawSpend, approved + 1, SUPPLY);
        assertTrue(token.approve(spender, approved));
        assertTrue(token.approve(bob, 1));
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, spender, approved, amount)
        );
        vm.prank(spender);
        token.transferFrom(address(this), alice, amount);
        assertEq(token.allowance(address(this), spender), approved);
        assertEq(token.allowance(address(this), bob), 1);
        assertEq(token.balanceOf(address(this)), SUPPLY);
        assertEq(token.balanceOf(alice), 0);
        assertEq(token.balanceOf(spender), 0);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function testFuzz_insufficientBalanceRestoresAnyFiniteAllowance(
        uint256 rawBalance,
        uint256 rawSpend,
        uint256 rawApproval
    ) public {
        uint256 balance = bound(rawBalance, 0, SUPPLY - 1);
        uint256 amount = bound(rawSpend, balance + 1, type(uint256).max - 1);
        uint256 approved = bound(rawApproval, amount, type(uint256).max - 1);
        assertTrue(token.transfer(alice, balance));
        vm.prank(alice);
        assertTrue(token.approve(spender, approved));
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, alice, balance, amount));
        vm.prank(spender);
        token.transferFrom(alice, bob, amount);
        assertEq(token.allowance(alice, spender), approved);
        assertEq(token.balanceOf(alice), balance);
        assertEq(token.balanceOf(bob), 0);
        assertEq(token.balanceOf(address(this)), SUPPLY - balance);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function testFuzz_zeroRecipientRestoresAnyFiniteAllowance(uint256 rawAmount, uint256 rawApproval) public {
        uint256 amount = bound(rawAmount, 0, SUPPLY);
        uint256 approved = bound(rawApproval, amount, type(uint256).max - 1);
        assertTrue(token.approve(spender, approved));
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidReceiver.selector, address(0)));
        vm.prank(spender);
        token.transferFrom(address(this), address(0), amount);
        assertEq(token.allowance(address(this), spender), approved);
        assertEq(token.balanceOf(address(this)), SUPPLY);
        assertEq(token.balanceOf(address(0)), 0);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function testFuzz_selfTransferFromPreservesBalanceButConsumesPermission(uint256 rawAmount, uint256 rawApproval)
        public
    {
        uint256 amount = bound(rawAmount, 0, SUPPLY);
        uint256 approved = bound(rawApproval, amount, type(uint256).max - 1);
        assertTrue(token.approve(spender, approved));
        vm.expectEmit(true, true, false, true, address(token));
        emit Transfer(address(this), address(this), amount);
        vm.prank(spender);
        assertTrue(token.transferFrom(address(this), address(this), amount));
        assertEq(token.balanceOf(address(this)), SUPPLY);
        assertEq(token.balanceOf(spender), 0);
        assertEq(token.allowance(address(this), spender), approved - amount);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function testFuzz_approvalAndZeroTransfersAreIdempotent(uint256 approved, uint256 rawBalance) public {
        uint256 balance = bound(rawBalance, 0, SUPPLY);
        assertTrue(token.transfer(alice, balance));
        vm.startPrank(alice);
        assertTrue(token.approve(spender, approved));
        assertTrue(token.approve(spender, approved));
        assertTrue(token.transfer(bob, 0));
        assertTrue(token.transfer(alice, 0));
        vm.stopPrank();
        vm.prank(spender);
        assertTrue(token.transferFrom(alice, bob, 0));
        assertEq(token.allowance(alice, spender), approved);
        assertEq(token.balanceOf(alice), balance);
        assertEq(token.balanceOf(address(this)), SUPPLY - balance);
        assertEq(token.balanceOf(bob), 0);
        assertEq(token.balanceOf(spender), 0);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function testFuzz_splitDelegatedTransfersEqualOneCombinedTransfer(
        uint256 rawFirst,
        uint256 rawSecond,
        uint256 rawApproval
    ) public {
        uint256 first = bound(rawFirst, 0, SUPPLY);
        uint256 second = bound(rawSecond, 0, SUPPLY - first);
        uint256 approved = bound(rawApproval, first + second, type(uint256).max - 1);
        assertTrue(token.approve(spender, approved));
        uint256 snapshot = vm.snapshotState();
        vm.prank(spender);
        assertTrue(token.transferFrom(address(this), alice, first + second));
        uint256 combinedOwnerBalance = token.balanceOf(address(this));
        uint256 combinedRecipientBalance = token.balanceOf(alice);
        uint256 combinedAllowance = token.allowance(address(this), spender);

        assertTrue(vm.revertToStateAndDelete(snapshot));
        vm.startPrank(spender);
        assertTrue(token.transferFrom(address(this), alice, first));
        assertTrue(token.transferFrom(address(this), alice, second));
        vm.stopPrank();
        assertEq(token.balanceOf(address(this)), combinedOwnerBalance);
        assertEq(token.balanceOf(alice), combinedRecipientBalance);
        assertEq(token.allowance(address(this), spender), combinedAllowance);
        assertEq(token.balanceOf(address(this)) + token.balanceOf(alice), SUPPLY);
        assertEq(token.balanceOf(spender), 0);
        assertEq(token.totalSupply(), SUPPLY);
    }
}
