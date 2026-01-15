// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Test, console} from "forge-std/Test.sol";
import {MawariVestingSchedule} from "../src/MawariVesting.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {MawariToken} from "../src/utils/Token.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

contract VestingActiveCasesTest is Test {
    IERC20 public token;
    MawariVestingSchedule public mawariVesting;

    address public owner;
    address public beneficiary1;
    address public beneficiary2;
    address public beneficiary3;

    uint256 public constant INITIAL_SUPPLY = 1_000_000_000 * 10 ** 18;
    uint256 public constant DEPOSIT_AMOUNT = 100_000_000 * 10 ** 18;

    function setUp() public {
        owner = makeAddr("owner");
        beneficiary1 = makeAddr("beneficiary1");
        beneficiary2 = makeAddr("beneficiary2");
        beneficiary3 = makeAddr("beneficiary3");

        vm.prank(owner);
        token = new MawariToken("Mawari", "MAWARI", INITIAL_SUPPLY);

        // Deploy implementation contract
        MawariVestingSchedule implementation = new MawariVestingSchedule();

        // Deploy proxy contract
        vm.prank(owner);
        ERC1967Proxy proxy = new ERC1967Proxy(
            address(implementation),
            abi.encodeWithSelector(MawariVestingSchedule.initialize.selector, token, owner, true)
        );

        mawariVesting = MawariVestingSchedule(address(proxy));

        vm.startPrank(owner);
        token.approve(address(mawariVesting), DEPOSIT_AMOUNT);
        mawariVesting.deposit(DEPOSIT_AMOUNT);
        vm.stopPrank();
    }

    // ============ SET VESTING STATE FUNCTION TESTS ============

    function test_setVestingState_Success() public {
        // Setup vesting
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Verify initial state is active
        assertTrue(mawariVesting.getVesting(communityRoleId).active);

        // Deactivate vesting
        vm.prank(owner);
        vm.expectEmit(true, true, true, true);
        emit MawariVestingSchedule.VestingStateChanged(communityRoleId, false);
        mawariVesting.setVestingState(communityRoleId, false);

        assertFalse(mawariVesting.getVesting(communityRoleId).active);

        // Reactivate vesting
        vm.prank(owner);
        vm.expectEmit(true, true, true, true);
        emit MawariVestingSchedule.VestingStateChanged(communityRoleId, true);
        mawariVesting.setVestingState(communityRoleId, true);

        assertTrue(mawariVesting.getVesting(communityRoleId).active);
    }

    function test_setVestingState_OnlyOwner() public {
        address nonOwner = makeAddr("nonOwner");

        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        vm.prank(nonOwner);
        vm.expectRevert();
        mawariVesting.setVestingState(communityRoleId, false);

        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, false);
        assertFalse(mawariVesting.getVesting(communityRoleId).active);
    }

    function test_setVestingState_VestingNotInitialized() public {
        bytes32 nonExistentRoleId = keccak256(abi.encode("NonExistentRole"));

        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.VestingNotInitialized.selector);
        mawariVesting.setVestingState(nonExistentRoleId, false);
    }

    function test_setVestingState_AlreadySet() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Try to set to same value (true)
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.VestingStateAlreadySet.selector);
        mawariVesting.setVestingState(communityRoleId, true);

        // Deactivate first
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, false);

        // Try to set to same value (false)
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.VestingStateAlreadySet.selector);
        mawariVesting.setVestingState(communityRoleId, false);
    }

    // ============ AVAILABLE TO CLAIM TESTS ============

    function test_availableToClaim_InactiveVesting() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Fast forward past cliff
        vm.warp(block.timestamp + (1 * 30 days));

        // Should have tokens available when active
        uint256 availableWhenActive = mawariVesting.availableToClaim(communityRoleId);
        assertGt(availableWhenActive, 0);

        // Deactivate vesting
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, false);

        // Should have no tokens available when inactive
        uint256 availableWhenInactive = mawariVesting.availableToClaim(communityRoleId);
        assertEq(availableWhenInactive, 0);
    }

    function test_availableToClaim_ReactivatedVesting() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Fast forward past cliff
        vm.warp(block.timestamp + (1 * 30 days));

        // Deactivate and reactivate
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, false);

        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, true);

        // Should have tokens available again
        uint256 available = mawariVesting.availableToClaim(communityRoleId);
        assertGt(available, 0);
    }

    function test_availableToClaim_PartialClaimThenDeactivate() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Fast forward past cliff
        vm.warp(block.timestamp + (1 * 30 days));

        // Claim some tokens
        vm.prank(beneficiary1);
        mawariVesting.claim(communityRoleId);
        uint256 claimedAmount = token.balanceOf(beneficiary1);

        // Deactivate vesting
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, false);

        // Should have no more tokens available
        uint256 available = mawariVesting.availableToClaim(communityRoleId);
        assertEq(available, 0);

        // Beneficiary should still have previously claimed tokens
        assertEq(token.balanceOf(beneficiary1), claimedAmount);
    }

    // ============ CLAIM FUNCTION TESTS ============

    function test_claim_InactiveVesting() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Fast forward past cliff
        vm.warp(block.timestamp + (1 * 30 days));

        // Deactivate vesting
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, false);

        // Should not be able to claim
        vm.prank(beneficiary1);
        vm.expectRevert(MawariVestingSchedule.VestingNotActive.selector);
        mawariVesting.claim(communityRoleId);
    }

    function test_claim_ReactivatedVesting() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Fast forward past cliff
        vm.warp(block.timestamp + (1 * 30 days));

        // Deactivate vesting
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, false);

        // Reactivate vesting
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, true);

        // Should be able to claim again
        vm.prank(beneficiary1);
        mawariVesting.claim(communityRoleId);
        assertGt(token.balanceOf(beneficiary1), 0);
    }

    // ============ RELEASE VESTING TO ROLE TESTS ============

    function test_releaseVestingToRole_InactiveVesting() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Fast forward past cliff
        vm.warp(block.timestamp + (1 * 30 days));

        // Deactivate vesting
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, false);

        // Should not be able to release
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.VestingNotActive.selector);
        mawariVesting.releaseVestingToRole(communityRoleId);
    }

    function test_releaseVestingToRole_ReactivatedVesting() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Fast forward past cliff
        vm.warp(block.timestamp + (1 * 30 days));

        // Deactivate vesting
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, false);

        // Reactivate vesting
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, true);

        // Should be able to release again
        vm.prank(owner);
        mawariVesting.releaseVestingToRole(communityRoleId);
        assertGt(token.balanceOf(beneficiary1), 0);
    }

    // ============ REMAINING ALLOCATION TESTS ============

    function test_remainingAllocation_InactiveVesting() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Should have remaining allocation when active
        (uint256 remainingWhenActive, bool activeWhenActive) = mawariVesting.remainingAllocation(communityRoleId);
        assertEq(remainingWhenActive, 1000 * 10 ** 18);
        assertTrue(activeWhenActive, "Vesting should be active");

        // Deactivate vesting
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, false);

        // Should have no remaining allocation when inactive
        (uint256 remainingWhenInactive, bool activeWhenInactive) = mawariVesting.remainingAllocation(communityRoleId);
        assertEq(remainingWhenInactive, 0);
        assertFalse(activeWhenInactive, "Vesting should be inactive");
    }

    function test_remainingAllocation_PartialClaimThenDeactivate() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Fast forward past cliff
        vm.warp(block.timestamp + (1 * 30 days));

        // Claim some tokens
        vm.prank(beneficiary1);
        mawariVesting.claim(communityRoleId);

        // Should have remaining allocation
        (uint256 remainingBeforeDeactivate, bool activeBeforeDeactivate) =
            mawariVesting.remainingAllocation(communityRoleId);
        assertLt(remainingBeforeDeactivate, 1000 * 10 ** 18);
        assertGt(remainingBeforeDeactivate, 0);
        assertTrue(activeBeforeDeactivate, "Vesting should be active");

        // Deactivate vesting
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, false);

        // Should have no remaining allocation when inactive
        (uint256 remainingWhenInactive, bool activeWhenInactive) = mawariVesting.remainingAllocation(communityRoleId);
        assertEq(remainingWhenInactive, 0);
        assertFalse(activeWhenInactive, "Vesting should be inactive");
    }

    // ============ MULTIPLE ROLES TESTS ============

    function test_multipleRoles_IndependentActiveStates() public {
        // Setup multiple vestings
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 3000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        mawariVesting.addVesting(beneficiary2, 2000 * 10 ** 18, 0, 6, block.timestamp, "Foundation");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        bytes32 foundationRoleId = mawariVesting.getRoleId("Foundation");

        // Fast forward past cliff
        vm.warp(block.timestamp + (1 * 30 days));

        // Deactivate only Community vesting
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, false);

        // Community should have no tokens available
        assertEq(mawariVesting.availableToClaim(communityRoleId), 0);

        // Foundation should still have tokens available
        assertGt(mawariVesting.availableToClaim(foundationRoleId), 0);

        // Foundation should be able to claim
        vm.prank(beneficiary2);
        mawariVesting.claim(foundationRoleId);
        assertGt(token.balanceOf(beneficiary2), 0);

        // Community should not be able to claim
        vm.prank(beneficiary1);
        vm.expectRevert(MawariVestingSchedule.VestingNotActive.selector);
        mawariVesting.claim(communityRoleId);
    }

    function test_multipleRoles_DeactivateAll() public {
        // Setup multiple vestings
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 3000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        mawariVesting.addVesting(beneficiary2, 2000 * 10 ** 18, 0, 6, block.timestamp, "Foundation");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        bytes32 foundationRoleId = mawariVesting.getRoleId("Foundation");

        // Fast forward past cliff
        vm.warp(block.timestamp + (1 * 30 days));

        // Deactivate both vestings
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, false);

        vm.prank(owner);
        mawariVesting.setVestingState(foundationRoleId, false);

        // Both should have no tokens available
        assertEq(mawariVesting.availableToClaim(communityRoleId), 0);
        assertEq(mawariVesting.availableToClaim(foundationRoleId), 0);

        // Neither should be able to claim
        vm.prank(beneficiary1);
        vm.expectRevert(MawariVestingSchedule.VestingNotActive.selector);
        mawariVesting.claim(communityRoleId);

        vm.prank(beneficiary2);
        vm.expectRevert(MawariVestingSchedule.VestingNotActive.selector);
        mawariVesting.claim(foundationRoleId);
    }

    // ============ EDGE CASES TESTS ============

    function test_edgeCase_DeactivateBeforeCliff() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 6, 12, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Deactivate before cliff period
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, false);

        // Should have no tokens available
        assertEq(mawariVesting.availableToClaim(communityRoleId), 0);

        // Fast forward past cliff (7 months total, 1 month after cliff)
        vm.warp(block.timestamp + (7 * 30 days));

        // Should still have no tokens available (inactive)
        assertEq(mawariVesting.availableToClaim(communityRoleId), 0);

        // Reactivate
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, true);

        // Should have no tokens available because the 1 month after cliff was paused
        // Paused time after cliff doesn't count toward vesting
        assertEq(mawariVesting.availableToClaim(communityRoleId), 0);

        // Fast forward 1 more month while active (now 2 months after cliff, 1 month active)
        vm.warp(block.timestamp + (1 * 30 days));

        // Should now have tokens available (1 month of active vesting time)
        assertGt(mawariVesting.availableToClaim(communityRoleId), 0);
    }

    function test_edgeCase_DeactivateAfterFullVesting() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Fast forward past full vesting period
        vm.warp(block.timestamp + (7 * 30 days));

        // Should have full amount available
        assertEq(mawariVesting.availableToClaim(communityRoleId), 1000 * 10 ** 18);

        // Deactivate
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, false);

        // Should have no tokens available
        assertEq(mawariVesting.availableToClaim(communityRoleId), 0);

        // Reactivate
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, true);

        // Should have full amount available again
        assertEq(mawariVesting.availableToClaim(communityRoleId), 1000 * 10 ** 18);
    }

    function test_edgeCase_MultipleToggleStates() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Fast forward past cliff
        vm.warp(block.timestamp + (1 * 30 days));

        // Toggle multiple times
        vm.startPrank(owner);
        mawariVesting.setVestingState(communityRoleId, false);
        assertEq(mawariVesting.availableToClaim(communityRoleId), 0);

        mawariVesting.setVestingState(communityRoleId, true);
        assertGt(mawariVesting.availableToClaim(communityRoleId), 0);

        mawariVesting.setVestingState(communityRoleId, false);
        assertEq(mawariVesting.availableToClaim(communityRoleId), 0);

        mawariVesting.setVestingState(communityRoleId, true);
        assertGt(mawariVesting.availableToClaim(communityRoleId), 0);
        vm.stopPrank();
    }

    // ============ INTEGRATION TESTS ============

    function test_integration_CompleteWorkflow() public {
        // Setup vesting
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Fast forward past cliff
        vm.warp(block.timestamp + (1 * 30 days));

        // 1. Claim some tokens while active
        vm.prank(beneficiary1);
        mawariVesting.claim(communityRoleId);
        uint256 claimedAmount = token.balanceOf(beneficiary1);
        assertGt(claimedAmount, 0);

        // 2. Deactivate vesting
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, false);

        // 3. Verify no more tokens available
        assertEq(mawariVesting.availableToClaim(communityRoleId), 0);
        (uint256 remaining, bool active) = mawariVesting.remainingAllocation(communityRoleId);
        assertEq(remaining, 0);
        assertFalse(active, "Vesting should be inactive");

        // 4. Try to claim (should fail)
        vm.prank(beneficiary1);
        vm.expectRevert(MawariVestingSchedule.VestingNotActive.selector);
        mawariVesting.claim(communityRoleId);

        // 5. Try to release (should fail)
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.VestingNotActive.selector);
        mawariVesting.releaseVestingToRole(communityRoleId);

        // 6. Reactivate vesting
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, true);

        // 7. Verify tokens available again (should be 0 since we already claimed everything available at this time)
        assertEq(mawariVesting.availableToClaim(communityRoleId), 0);
        // remainingAllocation should be > 0 since we only claimed partial amount
        (uint256 remainingAfterReactivate, bool activeAfterReactivate) =
            mawariVesting.remainingAllocation(communityRoleId);
        assertGt(remainingAfterReactivate, 0);
        assertTrue(activeAfterReactivate, "Vesting should be active");

        // 8. Fast forward past full vesting period to make all tokens available
        vm.warp(block.timestamp + (6 * 30 days));

        // 9. Now claim remaining tokens
        vm.prank(beneficiary1);
        mawariVesting.claim(communityRoleId);

        // 10. Verify full amount claimed
        assertEq(token.balanceOf(beneficiary1), 1000 * 10 ** 18);
    }

    function test_integration_WithPauseFunctionality() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Fast forward past cliff
        vm.warp(block.timestamp + (1 * 30 days));

        // 1. Deactivate vesting
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, false);

        // 2. Pause contract
        vm.prank(owner);
        mawariVesting.pause();

        // 3. Try to reactivate vesting (should work, pause doesn't affect setVestingState)
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, true);

        // 4. Verify vesting is active again
        assertTrue(mawariVesting.getVesting(communityRoleId).active);

        // 5. Unpause contract
        vm.prank(owner);
        mawariVesting.unpause();

        // 6. Should be able to claim now
        vm.prank(beneficiary1);
        mawariVesting.claim(communityRoleId);
        assertGt(token.balanceOf(beneficiary1), 0);
    }

    // ============ EVENT TESTS ============

    function test_events_VestingStateChanged() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Test deactivation event
        vm.prank(owner);
        vm.expectEmit(true, true, true, true);
        emit MawariVestingSchedule.VestingStateChanged(communityRoleId, false);
        mawariVesting.setVestingState(communityRoleId, false);

        // Test reactivation event
        vm.prank(owner);
        vm.expectEmit(true, true, true, true);
        emit MawariVestingSchedule.VestingStateChanged(communityRoleId, true);
        mawariVesting.setVestingState(communityRoleId, true);
    }

    // ============ ERROR TESTS ============

    function test_error_InvalidRoleId() public {
        bytes32 invalidRoleId = keccak256(abi.encode("InvalidRole"));

        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.VestingNotInitialized.selector);
        mawariVesting.setVestingState(invalidRoleId, false);
    }

    function test_error_ZeroRoleId() public {
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.VestingNotInitialized.selector);
        mawariVesting.setVestingState(bytes32(0), false);
    }

    function test_error_MaxRoleId() public {
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.VestingNotInitialized.selector);
        mawariVesting.setVestingState(bytes32(type(uint256).max), false);
    }
}
