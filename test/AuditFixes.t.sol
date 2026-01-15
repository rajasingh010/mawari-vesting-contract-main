// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.27;

import {Test, console} from "forge-std/Test.sol";
import {MawariVestingSchedule} from "../src/MawariVesting.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {MawariToken} from "../src/utils/Token.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

/**
 * @title AuditFixesTest
 * @notice Comprehensive tests for all audit fixes implemented in MawariVestingSchedule
 */
contract AuditFixesTest is Test {
    IERC20 public token;
    MawariVestingSchedule public mawariVesting;

    address public owner;
    address public beneficiary1;
    address public beneficiary2;
    address public beneficiary3;

    uint256 public constant INITIAL_SUPPLY = 1_000_000_000 * 10 ** 18;
    uint256 public constant VESTING_AMOUNT = 1_000_000 * 10 ** 18;

    function setUp() public {
        owner = makeAddr("owner");
        beneficiary1 = makeAddr("beneficiary1");
        beneficiary2 = makeAddr("beneficiary2");
        beneficiary3 = makeAddr("beneficiary3");

        // Deploy token
        vm.prank(owner);
        token = new MawariToken("Mawari", "MAWARI", INITIAL_SUPPLY);

        // Deploy vesting contract
        MawariVestingSchedule implementation = new MawariVestingSchedule();
        vm.prank(owner);
        ERC1967Proxy proxy = new ERC1967Proxy(
            address(implementation),
            abi.encodeWithSelector(MawariVestingSchedule.initialize.selector, token, owner, true)
        );
        mawariVesting = MawariVestingSchedule(address(proxy));
    }

    // ============ Test 1: Unfunded Vesting Entries Fix ============

    /// @notice Test that addVesting transfers tokens and checks allowance
    function test_UnfundedVesting_TokensTransferredDuringAddVesting() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;

        // Approve tokens
        token.approve(address(mawariVesting), amount);

        uint256 contractBalanceBefore = token.balanceOf(address(mawariVesting));
        uint256 ownerBalanceBefore = token.balanceOf(owner);

        // Add vesting - should transfer tokens
        mawariVesting.addVesting(
            beneficiary1,
            amount,
            0, // cliffMonths
            12, // vestingMonths
            startTime,
            "Investor"
        );

        uint256 contractBalanceAfter = token.balanceOf(address(mawariVesting));
        uint256 ownerBalanceAfter = token.balanceOf(owner);

        // Verify tokens were transferred
        assertEq(contractBalanceAfter - contractBalanceBefore, amount, "Tokens should be transferred to contract");
        assertEq(ownerBalanceBefore - ownerBalanceAfter, amount, "Tokens should be deducted from owner");
        vm.stopPrank();
    }

    /// @notice Test that addVesting reverts with InsufficientAllowance if not approved
    function test_UnfundedVesting_RevertsOnInsufficientAllowance() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;

        // Don't approve tokens
        // token.approve(address(mawariVesting), amount); // Commented out

        vm.expectRevert(MawariVestingSchedule.InsufficientAllowance.selector);
        mawariVesting.addVesting(beneficiary1, amount, 0, 12, startTime, "Investor");
        vm.stopPrank();
    }

    /// @notice Test that totalAllocated is updated when vesting is added
    function test_UnfundedVesting_TotalAllocatedUpdated() public {
        vm.startPrank(owner);
        uint256 amount1 = VESTING_AMOUNT;
        uint256 amount2 = VESTING_AMOUNT * 2;
        uint256 startTime = block.timestamp + 1 days;

        token.approve(address(mawariVesting), amount1 + amount2);

        assertEq(mawariVesting.totalAllocated(), 0, "Initial totalAllocated should be 0");

        mawariVesting.addVesting(beneficiary1, amount1, 0, 12, startTime, "Investor");
        assertEq(mawariVesting.totalAllocated(), amount1, "totalAllocated should equal first vesting amount");

        mawariVesting.addVesting(beneficiary2, amount2, 0, 12, startTime, "Team");
        assertEq(mawariVesting.totalAllocated(), amount1 + amount2, "totalAllocated should sum all vestings");
        vm.stopPrank();
    }

    // ============ Test 3: Privileged Withdrawals Ignore Vesting Commitments Fix ============

    /// @notice Test that withdraw respects totalAllocated and doesn't allow over-withdrawal
    function test_WithdrawProtection_RespectsTotalAllocated() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, 0, 12, startTime, "Investor");

        // Deposit extra tokens
        uint256 extraAmount = 500_000 * 10 ** 18;
        token.approve(address(mawariVesting), extraAmount);
        mawariVesting.deposit(extraAmount);

        uint256 freeBalance = mawariVesting.getFreeBalance();
        assertEq(freeBalance, extraAmount, "Free balance should equal extra deposit");

        // Should be able to withdraw free balance
        mawariVesting.withdraw(beneficiary2, freeBalance);
        assertEq(token.balanceOf(beneficiary2), freeBalance, "Should withdraw free balance");

        // Should not be able to withdraw more than free balance
        vm.expectRevert(MawariVestingSchedule.InsufficientFreeBalance.selector);
        mawariVesting.withdraw(beneficiary2, 1);
        vm.stopPrank();
    }

    /// @notice Test getFreeBalance returns correct value
    function test_WithdrawProtection_GetFreeBalance() public {
        vm.startPrank(owner);
        uint256 vestingAmount = VESTING_AMOUNT;
        uint256 depositAmount = 2_000_000 * 10 ** 18;
        uint256 startTime = block.timestamp + 1 days;

        // Add vesting
        token.approve(address(mawariVesting), vestingAmount);
        mawariVesting.addVesting(beneficiary1, vestingAmount, 0, 12, startTime, "Investor");

        // Deposit extra
        token.approve(address(mawariVesting), depositAmount);
        mawariVesting.deposit(depositAmount);

        uint256 freeBalance = mawariVesting.getFreeBalance();
        uint256 expectedFree = depositAmount; // Only deposit is free, vesting is allocated

        assertEq(freeBalance, expectedFree, "Free balance should equal deposit amount");
        vm.stopPrank();
    }

    /// @notice Test that getFreeBalance returns 0 when contract balance equals totalAllocated
    function test_WithdrawProtection_FreeBalanceZeroWhenFullyAllocated() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, 0, 12, startTime, "Investor");

        uint256 freeBalance = mawariVesting.getFreeBalance();
        assertEq(freeBalance, 0, "Free balance should be 0 when fully allocated");

        // Should not be able to withdraw anything
        vm.expectRevert(MawariVestingSchedule.InsufficientFreeBalance.selector);
        mawariVesting.withdraw(beneficiary2, 1);
        vm.stopPrank();
    }

    // ============ Test 4: Combined Duration Validation Fix ============

    /// @notice Test that combined cliff + vesting duration is validated
    function test_CombinedDuration_ValidatesTotalDuration() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;

        // Approve enough for all vestings
        token.approve(address(mawariVesting), amount * 5);

        // Valid: 60 + 60 = 120 (exactly at limit)
        mawariVesting.addVesting(beneficiary1, amount, 60, 60, startTime, "Investor");

        // Invalid: 60 + 61 = 121 (exceeds limit)
        vm.expectRevert(MawariVestingSchedule.InvalidDuration.selector);
        mawariVesting.addVesting(beneficiary2, amount, 60, 61, startTime, "Team");

        // Invalid: 61 + 60 = 121 (exceeds limit)
        vm.expectRevert(MawariVestingSchedule.InvalidDuration.selector);
        mawariVesting.addVesting(beneficiary3, amount, 61, 60, startTime, "Foundation");

        // Valid: 0 + 120 = 120 (at limit)
        mawariVesting.addVesting(beneficiary2, amount, 0, 120, startTime, "Team");

        // Valid: 120 + 1 = 121 would exceed, but 119 + 1 = 120 is valid
        // Note: Can't use 120 + 0 because vestingMonths must be > 0
        // Test with 119 + 1 = 120 (at limit)
        mawariVesting.addVesting(beneficiary3, amount, 119, 1, startTime, "Foundation");
        vm.stopPrank();
    }

    /// @notice Test that individual validations still work
    function test_CombinedDuration_IndividualValidationsStillWork() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;

        token.approve(address(mawariVesting), amount * 2);

        // Invalid vestingMonths (0 is invalid)
        vm.expectRevert(MawariVestingSchedule.InvalidVestingMonths.selector);
        mawariVesting.addVesting(beneficiary1, amount, 0, 0, startTime, "Investor");

        // Invalid vestingMonths (> MAX_MONTHS)
        vm.expectRevert(MawariVestingSchedule.InvalidVestingMonths.selector);
        mawariVesting.addVesting(beneficiary1, amount, 0, 121, startTime, "Investor");

        // Invalid cliffMonths (> MAX_MONTHS)
        vm.expectRevert(MawariVestingSchedule.InvalidCliffMonths.selector);
        mawariVesting.addVesting(beneficiary1, amount, 121, 1, startTime, "Investor");
        vm.stopPrank();
    }

    // ============ Test 5: remainingAllocation Returns Tuple Fix ============

    /// @notice Test that remainingAllocation returns tuple with remaining and active status
    function test_RemainingAllocation_ReturnsTuple() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, 0, 12, startTime, "Investor");

        bytes32 roleId = mawariVesting.getRoleId("Investor");

        // Active vesting with remaining allocation
        (uint256 remaining, bool active) = mawariVesting.remainingAllocation(roleId);
        assertEq(remaining, amount, "Remaining should equal total amount initially");
        assertTrue(active, "Vesting should be active");

        // Deactivate vesting
        mawariVesting.setVestingState(roleId, false);

        (remaining, active) = mawariVesting.remainingAllocation(roleId);
        assertEq(remaining, 0, "Remaining should be 0 for inactive vesting");
        assertFalse(active, "Vesting should be inactive");

        // Reactivate
        mawariVesting.setVestingState(roleId, true);

        (remaining, active) = mawariVesting.remainingAllocation(roleId);
        assertEq(remaining, amount, "Remaining should be restored when reactivated");
        assertTrue(active, "Vesting should be active again");
        vm.stopPrank();
    }

    /// @notice Test that remainingAllocation distinguishes inactive from fully claimed
    function test_RemainingAllocation_DistinguishesInactiveFromFullyClaimed() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, 0, 12, startTime, "Investor");

        bytes32 roleId = mawariVesting.getRoleId("Investor");

        // Fast forward to allow full vesting
        vm.warp(startTime + 400 days); // More than 12 months

        // Claim all tokens
        vm.stopPrank();
        vm.prank(beneficiary1);
        mawariVesting.claim(roleId);
        vm.startPrank(owner);

        // Fully claimed but active
        (uint256 remaining, bool active) = mawariVesting.remainingAllocation(roleId);
        assertEq(remaining, 0, "Remaining should be 0 when fully claimed");
        assertTrue(active, "Vesting should still be active");

        // Deactivate
        mawariVesting.setVestingState(roleId, false);

        // Inactive
        (remaining, active) = mawariVesting.remainingAllocation(roleId);
        assertEq(remaining, 0, "Remaining should be 0 when inactive");
        assertFalse(active, "Vesting should be inactive");

        // Can distinguish: (0, true) = fully claimed, (0, false) = inactive
        vm.stopPrank();
    }

    /// @notice Test that remainingAllocation reverts for uninitialized vesting
    function test_RemainingAllocation_RevertsForUninitialized() public {
        bytes32 fakeRoleId = keccak256("NonExistentRole");

        vm.expectRevert(MawariVestingSchedule.VestingNotInitialized.selector);
        mawariVesting.remainingAllocation(fakeRoleId);
    }

    // ============ Test 6: Overflow Protection Fix ============

    /// @notice Test that overflow check prevents parameters that would overflow
    function test_OverflowProtection_PreventsOverflow() public {
        vm.startPrank(owner);
        uint256 startTime = block.timestamp + 1 days;

        // Calculate maximum safe amount: type(uint256).max / MAX_MONTHS
        // This is the largest amount that won't cause overflow in: amount * monthsPassed
        uint256 maxSafeAmount = type(uint256).max / mawariVesting.MAX_MONTHS();

        // Test with an amount that exceeds the safe limit
        // Note: We can't actually transfer this much (token supply limitation),
        // but the overflow check happens BEFORE the transfer, so it should revert first
        uint256 overflowAmount = maxSafeAmount + 1;

        // Approve a very large amount (we won't actually transfer due to overflow check)
        token.approve(address(mawariVesting), type(uint256).max);

        // The overflow check should catch this before attempting token transfer
        // The check is: amount > type(uint256).max / MAX_MONTHS
        vm.expectRevert(MawariVestingSchedule.ParametersLeadToOverflow.selector);
        mawariVesting.addVesting(beneficiary1, overflowAmount, 0, 120, startTime, "Investor");
        vm.stopPrank();
    }

    /// @notice Test that overflow check works with different vesting durations
    function test_OverflowProtection_WorksWithDifferentDurations() public {
        vm.startPrank(owner);
        uint256 startTime = block.timestamp + 1 days;

        // Maximum safe amount is based on MAX_MONTHS (120)
        // The check uses MAX_MONTHS regardless of actual vesting duration
        // because monthsPassed can be up to vestingDurationInMonths (which is <= MAX_MONTHS)
        uint256 maxSafeAmount = type(uint256).max / mawariVesting.MAX_MONTHS();
        uint256 overflowAmount = maxSafeAmount + 1;

        token.approve(address(mawariVesting), type(uint256).max);

        // Should revert for overflow amount even with very short duration
        // because the check is: amount > type(uint256).max / MAX_MONTHS
        // This ensures amount * MAX_MONTHS won't overflow, regardless of actual duration
        vm.expectRevert(MawariVestingSchedule.ParametersLeadToOverflow.selector);
        mawariVesting.addVesting(
            beneficiary1,
            overflowAmount,
            0,
            1, // Very short duration, but still checked against MAX_MONTHS
            startTime,
            "Investor"
        );
        vm.stopPrank();
    }

    // ============ Test 7: Paused Vesting Retroactive Unlock Fix ============

    /// @notice Test that pause timestamp is recorded when pausing
    function test_PausedVesting_PauseTimestampRecorded() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, 0, 12, startTime, "Investor");

        bytes32 roleId = mawariVesting.getRoleId("Investor");
        MawariVestingSchedule.VestingSchedule memory schedule = mawariVesting.getVesting(roleId);

        // Initially, pausedAt should be 0
        assertEq(schedule.pausedAt, 0, "pausedAt should be 0 initially");
        assertEq(schedule.totalPausedTime, 0, "totalPausedTime should be 0 initially");

        // Fast forward to after start
        vm.warp(startTime + 30 days);

        // Pause vesting
        uint256 pauseTime = block.timestamp;
        mawariVesting.setVestingState(roleId, false);

        // Check that pausedAt is recorded
        schedule = mawariVesting.getVesting(roleId);
        assertEq(schedule.pausedAt, pauseTime, "pausedAt should be recorded when pausing");
        assertEq(schedule.totalPausedTime, 0, "totalPausedTime should still be 0");
        vm.stopPrank();
    }

    /// @notice Test that paused duration is accumulated when reactivating
    function test_PausedVesting_PausedDurationAccumulated() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, 0, 12, startTime, "Investor");

        bytes32 roleId = mawariVesting.getRoleId("Investor");

        // Fast forward to after start
        vm.warp(startTime + 30 days);

        // Pause vesting
        uint256 pauseTime = block.timestamp;
        mawariVesting.setVestingState(roleId, false);

        // Fast forward while paused (3 months = 90 days)
        uint256 pauseDuration = 90 days;
        vm.warp(pauseTime + pauseDuration);

        // Reactivate - should accumulate paused time
        mawariVesting.setVestingState(roleId, true);

        MawariVestingSchedule.VestingSchedule memory schedule = mawariVesting.getVesting(roleId);
        assertEq(schedule.pausedAt, 0, "pausedAt should be reset to 0 when reactivated");
        assertEq(schedule.totalPausedTime, pauseDuration, "totalPausedTime should accumulate paused duration");
        vm.stopPrank();
    }

    /// @notice Test that paused time is subtracted from elapsed time in availableToClaim
    function test_PausedVesting_PausedTimeSubtractedFromVesting() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT; // 1,000,000 tokens
        uint256 startTime = block.timestamp + 1 days;
        uint8 vestingMonths = 12;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, 0, vestingMonths, startTime, "Investor");

        bytes32 roleId = mawariVesting.getRoleId("Investor");

        // Fast forward 3 months (should vest 3/12 = 25%)
        vm.warp(startTime + 90 days);
        uint256 vestedAt3Months = mawariVesting.availableToClaim(roleId);
        uint256 expectedAt3Months = (amount * 3) / 12; // 3 months out of 12
        assertEq(vestedAt3Months, expectedAt3Months, "Should have 3 months vested");

        // Pause vesting
        uint256 pauseTime = block.timestamp;
        mawariVesting.setVestingState(roleId, false);

        // Fast forward 6 more months while paused (total 9 months elapsed, but 6 months paused)
        vm.warp(pauseTime + 180 days); // 6 months paused

        // While paused, availableToClaim should return 0 (because schedule is inactive)
        uint256 availableWhilePaused = mawariVesting.availableToClaim(roleId);
        assertEq(availableWhilePaused, 0, "Should return 0 while paused");

        // Reactivate - should accumulate 6 months of paused time
        mawariVesting.setVestingState(roleId, true);

        // After reactivation, should still only have 3 months vested (not 9 months)
        // Because 6 months were paused and don't count toward vesting
        uint256 vestedAfterReactivation = mawariVesting.availableToClaim(roleId);
        assertEq(
            vestedAfterReactivation, expectedAt3Months, "Should still only have 3 months vested after reactivation"
        );

        // Fast forward 3 more months (total 12 months elapsed, 6 months paused, so 6 months effective)
        vm.warp(block.timestamp + 90 days);

        // Should now have 6 months vested (3 months before pause + 3 months after reactivation)
        uint256 vestedAt6MonthsEffective = mawariVesting.availableToClaim(roleId);
        uint256 expectedAt6Months = (amount * 6) / 12; // 6 months out of 12
        assertEq(vestedAt6MonthsEffective, expectedAt6Months, "Should have 6 months vested (excluding paused time)");
        vm.stopPrank();
    }

    /// @notice Test the exact scenario from audit: pause at T=3 months, reactivate at T=9 months
    function test_PausedVesting_AuditScenario() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT; // 1,000,000 tokens
        uint256 startTime = block.timestamp;
        uint8 vestingMonths = 12;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, 0, vestingMonths, startTime, "Investor");

        bytes32 roleId = mawariVesting.getRoleId("Investor");

        // T=0: Start vesting
        vm.warp(startTime);

        // T=3 months: Pause vesting (beneficiary should have claimed 3/12 of tokens)
        vm.warp(startTime + 90 days); // 3 months
        uint256 vestedAt3Months = mawariVesting.availableToClaim(roleId);
        uint256 expectedAt3Months = (amount * 3) / 12;
        assertEq(vestedAt3Months, expectedAt3Months, "Should have 3 months vested at T=3");

        // Claim the 3 months
        vm.stopPrank();
        vm.prank(beneficiary1);
        mawariVesting.claim(roleId);
        vm.startPrank(owner);

        // Pause at T=3 months
        mawariVesting.setVestingState(roleId, false);

        // T=9 months: Reactivate (6 months have passed while paused)
        vm.warp(startTime + 270 days); // 9 months total

        // Reactivate
        mawariVesting.setVestingState(roleId, true);

        // availableToClaim should return 0 (not 6/12), because the 6 months were paused
        // Only 3 months have effectively passed (3 months before pause + 0 months after)
        uint256 availableAfterReactivation = mawariVesting.availableToClaim(roleId);
        assertEq(availableAfterReactivation, 0, "Should have 0 available (paused time doesn't count)");

        // Fast forward 3 more months (T=12 months total, but only 6 months effective)
        vm.warp(startTime + 360 days); // 12 months total

        // Should now have 6 months total vested (3 months before pause + 3 months after reactivation)
        // But 3 months were already claimed, so available should be 3 months worth
        uint256 availableAt12MonthsTotal = mawariVesting.availableToClaim(roleId);
        uint256 expectedAvailable = (amount * 3) / 12; // 3 months available (6 total - 3 claimed)
        assertEq(
            availableAt12MonthsTotal,
            expectedAvailable,
            "Should have 3 months available (6 total vested - 3 already claimed)"
        );
        vm.stopPrank();
    }

    /// @notice Test multiple pause/reactivate cycles
    function test_PausedVesting_MultiplePauseCycles() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, 0, 12, startTime, "Investor");

        bytes32 roleId = mawariVesting.getRoleId("Investor");

        vm.warp(startTime + 30 days); // 1 month

        // First pause: 1 month
        mawariVesting.setVestingState(roleId, false);
        uint256 pause1Start = block.timestamp;
        vm.warp(pause1Start + 30 days);
        mawariVesting.setVestingState(roleId, true);
        uint256 pause1Duration = 30 days;

        vm.warp(block.timestamp + 30 days); // 1 more month active

        // Second pause: 2 months
        mawariVesting.setVestingState(roleId, false);
        uint256 pause2Start = block.timestamp;
        vm.warp(pause2Start + 60 days);
        mawariVesting.setVestingState(roleId, true);
        uint256 pause2Duration = 60 days;

        // Check total paused time
        MawariVestingSchedule.VestingSchedule memory schedule = mawariVesting.getVesting(roleId);
        assertEq(schedule.totalPausedTime, pause1Duration + pause2Duration, "Should accumulate all paused durations");

        // Fast forward 1 more month
        vm.warp(block.timestamp + 30 days);

        // Total elapsed: 1 month (before pause1) + 1 month (after pause1) + 1 month (after pause2) = 3 months
        // Total paused: 1 month + 2 months = 3 months
        // Effective vesting: 3 months out of 12
        uint256 vested = mawariVesting.availableToClaim(roleId);
        uint256 expected = (amount * 3) / 12;
        assertEq(vested, expected, "Should have 3 months vested (excluding all paused time)");
        vm.stopPrank();
    }

    /// @notice Test that currently paused time is included in calculation
    function test_PausedVesting_CurrentPauseIncludedInCalculation() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, 0, 12, startTime, "Investor");

        bytes32 roleId = mawariVesting.getRoleId("Investor");

        vm.warp(startTime + 90 days); // 3 months

        // Pause
        mawariVesting.setVestingState(roleId, false);
        uint256 pauseStart = block.timestamp;

        // Fast forward 3 months while paused
        vm.warp(pauseStart + 90 days);

        // While paused, availableToClaim should return 0 (because schedule is inactive)
        uint256 availableWhilePaused = mawariVesting.availableToClaim(roleId);
        assertEq(availableWhilePaused, 0, "Should return 0 while paused");

        // Reactivate
        mawariVesting.setVestingState(roleId, true);

        // After reactivation, should still only have 3 months vested
        // The 3 months that passed while paused should not count
        uint256 vestedAfterReactivation = mawariVesting.availableToClaim(roleId);
        uint256 expected = (amount * 3) / 12;
        assertEq(vestedAfterReactivation, expected, "Should have 3 months vested (paused time excluded)");

        // Verify total paused time was accumulated
        MawariVestingSchedule.VestingSchedule memory schedule = mawariVesting.getVesting(roleId);
        assertEq(schedule.totalPausedTime, 90 days, "Should have accumulated 3 months of paused time");
        vm.stopPrank();
    }

    /// @notice Test pausing exactly at cliff end
    function test_PausedVesting_PauseExactlyAtCliffEnd() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;
        uint8 cliffMonths = 6;
        uint8 vestingMonths = 12;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, cliffMonths, vestingMonths, startTime, "Investor");

        bytes32 roleId = mawariVesting.getRoleId("Investor");

        // Fast forward to exactly cliff end
        uint256 cliffEndTime = startTime + (cliffMonths * 30 days);
        vm.warp(cliffEndTime);

        // Should have 0 vested (just at cliff end)
        assertEq(mawariVesting.availableToClaim(roleId), 0, "Should have 0 vested at cliff end");

        // Pause exactly at cliff end
        mawariVesting.setVestingState(roleId, false);

        // Fast forward 3 months while paused
        vm.warp(cliffEndTime + 90 days);

        // Reactivate
        mawariVesting.setVestingState(roleId, true);

        // Should still have 0 vested (all time was paused)
        assertEq(mawariVesting.availableToClaim(roleId), 0, "Should have 0 vested (all time was paused)");

        // Fast forward 1 month active
        vm.warp(block.timestamp + 30 days);

        // Should now have 1 month vested
        uint256 vested = mawariVesting.availableToClaim(roleId);
        uint256 expected = (amount * 1) / 12;
        assertEq(vested, expected, "Should have 1 month vested after active period");
        vm.stopPrank();
    }

    /// @notice Test pausing right after cliff ends (1 day after)
    function test_PausedVesting_PauseRightAfterCliff() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;
        uint8 cliffMonths = 6;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, cliffMonths, 12, startTime, "Investor");

        bytes32 roleId = mawariVesting.getRoleId("Investor");

        // Fast forward to 30 days after cliff end (1 month for vesting)
        uint256 cliffEndTime = startTime + (cliffMonths * 30 days);
        vm.warp(cliffEndTime + 30 days);

        // Should have some tokens vested (1 month after cliff)
        uint256 vestedBeforePause = mawariVesting.availableToClaim(roleId);
        assertGt(vestedBeforePause, 0, "Should have some tokens vested after cliff");

        // Pause immediately
        mawariVesting.setVestingState(roleId, false);

        // Fast forward 6 months while paused
        vm.warp(block.timestamp + 180 days);

        // Reactivate
        mawariVesting.setVestingState(roleId, true);

        // Should still have same amount as before pause (paused time doesn't count)
        uint256 vestedAfterReactivation = mawariVesting.availableToClaim(roleId);
        assertEq(vestedAfterReactivation, vestedBeforePause, "Should have same vested amount (paused time excluded)");
        vm.stopPrank();
    }

    /// @notice Test very long pause period (close to full vesting duration)
    function test_PausedVesting_VeryLongPausePeriod() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;
        uint8 vestingMonths = 12;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, 0, vestingMonths, startTime, "Investor");

        bytes32 roleId = mawariVesting.getRoleId("Investor");

        vm.warp(startTime + 30 days); // 1 month vested

        // Pause for 11 months (almost full vesting duration)
        mawariVesting.setVestingState(roleId, false);
        vm.warp(block.timestamp + 330 days); // 11 months paused

        // Reactivate
        mawariVesting.setVestingState(roleId, true);

        // Should still only have 1 month vested
        uint256 vested = mawariVesting.availableToClaim(roleId);
        uint256 expected = (amount * 1) / 12;
        assertEq(vested, expected, "Should still only have 1 month vested after long pause");

        // Fast forward 11 more months active
        vm.warp(block.timestamp + 330 days);

        // Should now have 12 months vested (1 before pause + 11 after)
        vested = mawariVesting.availableToClaim(roleId);
        expected = amount; // Full amount
        assertEq(vested, expected, "Should have full amount vested after active period");
        vm.stopPrank();
    }

    /// @notice Test pausing when minimal tokens have vested (right after cliff)
    function test_PausedVesting_PauseWhenNoTokensVested() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;
        uint8 cliffMonths = 6;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, cliffMonths, 12, startTime, "Investor");

        bytes32 roleId = mawariVesting.getRoleId("Investor");

        // Fast forward to 30 days after cliff (1 month for vesting)
        uint256 cliffEndTime = startTime + (cliffMonths * 30 days);
        vm.warp(cliffEndTime + 30 days);

        // Should have some tokens vested (1 month worth)
        uint256 vestedBefore = mawariVesting.availableToClaim(roleId);
        assertGt(vestedBefore, 0, "Should have some tokens vested");

        // Pause
        mawariVesting.setVestingState(roleId, false);

        // Fast forward 3 months
        vm.warp(block.timestamp + 90 days);

        // Reactivate
        mawariVesting.setVestingState(roleId, true);

        // Should have same amount as before pause
        uint256 vestedAfter = mawariVesting.availableToClaim(roleId);
        assertEq(vestedAfter, vestedBefore, "Should have same vested amount (paused time excluded)");
        vm.stopPrank();
    }

    /// @notice Test pausing when all tokens are already vested
    function test_PausedVesting_PauseWhenFullyVested() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp;
        uint8 vestingMonths = 12;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, 0, vestingMonths, startTime, "Investor");

        bytes32 roleId = mawariVesting.getRoleId("Investor");

        // Fast forward past full vesting period
        vm.warp(startTime + 400 days); // More than 12 months

        // Should have full amount vested
        uint256 vestedBefore = mawariVesting.availableToClaim(roleId);
        assertEq(vestedBefore, amount, "Should have full amount vested");

        // Pause (even though fully vested)
        mawariVesting.setVestingState(roleId, false);

        // Fast forward more
        vm.warp(block.timestamp + 90 days);

        // Reactivate
        mawariVesting.setVestingState(roleId, true);

        // Should still have full amount (can't vest more than 100%)
        uint256 vestedAfter = mawariVesting.availableToClaim(roleId);
        assertEq(vestedAfter, amount, "Should still have full amount (capped at 100%)");
        vm.stopPrank();
    }

    /// @notice Test totalAllocated decreases when tokens are released
    function test_PausedVesting_TotalAllocatedDecreasesOnRelease() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, 0, 12, startTime, "Investor");

        bytes32 roleId = mawariVesting.getRoleId("Investor");

        // Verify initial totalAllocated
        assertEq(mawariVesting.totalAllocated(), amount, "Initial totalAllocated should equal vesting amount");

        // Fast forward 3 months
        vm.warp(startTime + 90 days);

        uint256 vestedAmount = mawariVesting.availableToClaim(roleId);
        uint256 totalAllocatedBefore = mawariVesting.totalAllocated();

        // Release tokens
        mawariVesting.releaseVestingToRole(roleId);

        // totalAllocated should decrease by released amount
        uint256 totalAllocatedAfter = mawariVesting.totalAllocated();
        assertEq(
            totalAllocatedAfter,
            totalAllocatedBefore - vestedAmount,
            "totalAllocated should decrease by released amount"
        );
        vm.stopPrank();
    }

    /// @notice Test free balance stays same when tokens are released
    function test_PausedVesting_FreeBalanceStaysSameOnRelease() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;
        uint256 extraDeposit = 500_000 * 10 ** 18;

        token.approve(address(mawariVesting), amount + extraDeposit);
        mawariVesting.addVesting(beneficiary1, amount, 0, 12, startTime, "Investor");
        mawariVesting.deposit(extraDeposit);

        bytes32 roleId = mawariVesting.getRoleId("Investor");

        uint256 freeBalanceBefore = mawariVesting.getFreeBalance();
        assertEq(freeBalanceBefore, extraDeposit, "Free balance should equal extra deposit");

        // Fast forward and release tokens
        vm.warp(startTime + 90 days);
        mawariVesting.releaseVestingToRole(roleId);

        // Free balance should stay the same (both contract balance and totalAllocated decrease)
        uint256 freeBalanceAfter = mawariVesting.getFreeBalance();
        assertEq(freeBalanceAfter, freeBalanceBefore, "Free balance should remain the same");
        vm.stopPrank();
    }

    /// @notice Test pausing and reactivating in quick succession (same block)
    function test_PausedVesting_QuickPauseReactivate() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, 0, 12, startTime, "Investor");

        bytes32 roleId = mawariVesting.getRoleId("Investor");

        vm.warp(startTime + 90 days); // 3 months

        // Pause and immediately reactivate (same block)
        mawariVesting.setVestingState(roleId, false);
        mawariVesting.setVestingState(roleId, true);

        // Should have 3 months vested (no time was paused after cliff)
        uint256 vested = mawariVesting.availableToClaim(roleId);
        uint256 expected = (amount * 3) / 12;
        assertEq(vested, expected, "Should have 3 months vested (no paused time accumulated)");

        // Verify pausedAt is reset
        MawariVestingSchedule.VestingSchedule memory schedule = mawariVesting.getVesting(roleId);
        assertEq(schedule.pausedAt, 0, "pausedAt should be reset to 0");
        assertEq(schedule.totalPausedTime, 0, "totalPausedTime should be 0 (no time after cliff)");
        vm.stopPrank();
    }

    /// @notice Test multiple pauses before first reactivation
    function test_PausedVesting_MultiplePausesBeforeReactivation() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, 0, 12, startTime, "Investor");

        bytes32 roleId = mawariVesting.getRoleId("Investor");

        vm.warp(startTime + 30 days); // 1 month

        // First pause
        mawariVesting.setVestingState(roleId, false);
        vm.warp(block.timestamp + 30 days);

        // Try to pause again (should revert - already paused)
        vm.expectRevert(MawariVestingSchedule.VestingStateAlreadySet.selector);
        mawariVesting.setVestingState(roleId, false);

        // Reactivate
        mawariVesting.setVestingState(roleId, true);

        // Verify paused time was accumulated
        MawariVestingSchedule.VestingSchedule memory schedule = mawariVesting.getVesting(roleId);
        assertEq(schedule.totalPausedTime, 30 days, "Should have accumulated 1 month of paused time");
        vm.stopPrank();
    }

    /// @notice Test pause time exactly equals time after cliff
    function test_PausedVesting_PauseTimeEqualsTimeAfterCliff() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;
        uint8 cliffMonths = 6;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, cliffMonths, 12, startTime, "Investor");

        bytes32 roleId = mawariVesting.getRoleId("Investor");

        uint256 cliffEndTime = startTime + (cliffMonths * 30 days);
        vm.warp(cliffEndTime + 90 days); // 3 months after cliff

        // Should have 3 months vested before pause
        uint256 vestedBeforePause = mawariVesting.availableToClaim(roleId);
        uint256 expectedBefore = (amount * 3) / 12;
        assertEq(vestedBeforePause, expectedBefore, "Should have 3 months vested before pause");

        // Pause for 3 more months (pausing future time, not past time)
        mawariVesting.setVestingState(roleId, false);
        vm.warp(block.timestamp + 90 days); // 3 months paused

        // Reactivate
        mawariVesting.setVestingState(roleId, true);

        // Should still have 3 months vested (the 3 months that passed before pause still count)
        // The 3 months that were paused don't count
        assertEq(
            mawariVesting.availableToClaim(roleId),
            expectedBefore,
            "Should still have 3 months vested (paused time excluded)"
        );

        // Fast forward 1 month active
        vm.warp(block.timestamp + 30 days);

        // Should now have 4 months vested (3 before pause + 1 after reactivation)
        uint256 vested = mawariVesting.availableToClaim(roleId);
        uint256 expected = (amount * 4) / 12;
        assertEq(vested, expected, "Should have 4 months vested (3 before pause + 1 after)");
        vm.stopPrank();
    }

    /// @notice Test multiple roles paused at different times
    function test_PausedVesting_MultipleRolesPausedIndependently() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;

        token.approve(address(mawariVesting), amount * 2);
        mawariVesting.addVesting(beneficiary1, amount, 0, 12, startTime, "Investor");
        mawariVesting.addVesting(beneficiary2, amount, 0, 12, startTime, "Team");

        bytes32 investorRoleId = mawariVesting.getRoleId("Investor");
        bytes32 teamRoleId = mawariVesting.getRoleId("Team");

        vm.warp(startTime + 90 days); // 3 months

        // Pause only Investor role
        mawariVesting.setVestingState(investorRoleId, false);
        vm.warp(block.timestamp + 90 days); // 3 months paused for Investor

        // Team should continue vesting normally
        uint256 teamVested = mawariVesting.availableToClaim(teamRoleId);
        uint256 expectedTeam = (amount * 6) / 12; // 6 months (3 before + 3 after Investor pause)
        assertEq(teamVested, expectedTeam, "Team should have 6 months vested");

        // Reactivate Investor
        mawariVesting.setVestingState(investorRoleId, true);

        // Investor should still have 3 months vested (paused time excluded)
        uint256 investorVested = mawariVesting.availableToClaim(investorRoleId);
        uint256 expectedInvestor = (amount * 3) / 12;
        assertEq(investorVested, expectedInvestor, "Investor should have 3 months vested (paused time excluded)");

        // Now pause Team
        mawariVesting.setVestingState(teamRoleId, false);
        vm.warp(block.timestamp + 30 days); // 1 month paused for Team

        // Reactivate Team
        mawariVesting.setVestingState(teamRoleId, true);

        // Team should still have 6 months vested (1 month pause excluded)
        teamVested = mawariVesting.availableToClaim(teamRoleId);
        assertEq(teamVested, expectedTeam, "Team should still have 6 months vested (pause excluded)");
        vm.stopPrank();
    }

    /// @notice Test very short pause periods
    function test_PausedVesting_VeryShortPausePeriods() public {
        vm.startPrank(owner);
        uint256 amount = VESTING_AMOUNT;
        uint256 startTime = block.timestamp + 1 days;

        token.approve(address(mawariVesting), amount);
        mawariVesting.addVesting(beneficiary1, amount, 0, 12, startTime, "Investor");

        bytes32 roleId = mawariVesting.getRoleId("Investor");

        vm.warp(startTime + 90 days); // 3 months

        // Pause for just 1 day
        mawariVesting.setVestingState(roleId, false);
        vm.warp(block.timestamp + 1 days);
        mawariVesting.setVestingState(roleId, true);

        // Should still have 3 months vested (1 day pause is negligible but should be tracked)
        uint256 vested = mawariVesting.availableToClaim(roleId);
        uint256 expected = (amount * 3) / 12;
        // Allow for small rounding differences due to 1 day pause
        assertApproxEqRel(vested, expected, 0.01e18, "Should have approximately 3 months vested");

        // Verify paused time was tracked
        MawariVestingSchedule.VestingSchedule memory schedule = mawariVesting.getVesting(roleId);
        assertEq(schedule.totalPausedTime, 1 days, "Should have tracked 1 day of paused time");
        vm.stopPrank();
    }

    // ============ Integration Tests ============

    /// @notice Test complete workflow with all fixes
    function test_Integration_CompleteWorkflow() public {
        vm.startPrank(owner);
        uint256 amount1 = VESTING_AMOUNT;
        uint256 amount2 = VESTING_AMOUNT * 2;
        uint256 startTime = block.timestamp + 1 days;

        // Approve and add multiple vestings
        token.approve(address(mawariVesting), amount1 + amount2);

        mawariVesting.addVesting(beneficiary1, amount1, 0, 12, startTime, "Investor");
        mawariVesting.addVesting(beneficiary2, amount2, 6, 12, startTime, "Team");

        // Verify totalAllocated
        assertEq(mawariVesting.totalAllocated(), amount1 + amount2, "totalAllocated should sum all vestings");

        // Note: After addVesting, tokens are transferred to contract, so contract balance = amount1 + amount2
        // Deposit extra tokens to have free balance for withdrawal test
        uint256 extraAmount = 500_000 * 10 ** 18;
        token.approve(address(mawariVesting), extraAmount);
        mawariVesting.deposit(extraAmount);

        // Verify free balance (should be extraAmount since vesting tokens are allocated)
        uint256 freeBalance = mawariVesting.getFreeBalance();
        assertEq(freeBalance, extraAmount, "Free balance should equal extra deposit");

        // Fast forward
        vm.warp(startTime + 90 days);

        // Check remaining allocations
        bytes32 investorRoleId = mawariVesting.getRoleId("Investor");
        (uint256 remaining, bool active) = mawariVesting.remainingAllocation(investorRoleId);
        assertGt(remaining, 0, "Should have remaining allocation");
        assertTrue(active, "Should be active");

        // Release vested tokens to old beneficiary before updating address
        uint256 vestedBefore = mawariVesting.availableToClaim(investorRoleId);
        uint256 beneficiary1BalanceBefore = token.balanceOf(beneficiary1);
        uint256 ownerBalanceBefore = token.balanceOf(owner);

        // Release tokens to the old beneficiary
        mawariVesting.releaseVestingToRole(investorRoleId);
        assertEq(
            token.balanceOf(beneficiary1) - beneficiary1BalanceBefore,
            vestedBefore,
            "Old beneficiary should receive vested tokens via releaseVestingToRole"
        );

        // Update beneficiary address (old beneficiary already received their vested tokens)
        mawariVesting.updateBeneficiaryAddress(investorRoleId, beneficiary3);

        // Verify new beneficiary is set
        assertEq(mawariVesting.roleToAddress(investorRoleId), beneficiary3, "New beneficiary should be set");

        // Free balance stays the same when tokens are released
        // (both contract balance and totalAllocated decrease by the same amount)
        uint256 freeBalanceAfter = mawariVesting.getFreeBalance();
        assertEq(
            freeBalanceAfter,
            freeBalance,
            "Free balance should remain the same (totalAllocated decreases with contract balance)"
        );

        // Withdraw remaining free balance
        mawariVesting.withdraw(owner, freeBalanceAfter);
        assertEq(
            token.balanceOf(owner), ownerBalanceBefore + freeBalanceAfter, "Owner should receive remaining free balance"
        );

        vm.stopPrank();
    }
}

