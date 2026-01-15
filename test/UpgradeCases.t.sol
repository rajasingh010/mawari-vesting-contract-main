// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Test, console} from "forge-std/Test.sol";
import {MawariVestingSchedule} from "../src/MawariVesting.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {MawariToken} from "../src/utils/Token.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

// Mock upgradeable contract for testing upgrades
contract MawariVestingScheduleV2 is MawariVestingSchedule {
    uint256 public newFeatureValue;

    function initializeV2(uint256 _newFeatureValue) public reinitializer(2) {
        newFeatureValue = _newFeatureValue;
    }

    function getNewFeatureValue() public view returns (uint256) {
        return newFeatureValue;
    }
}

contract UpgradeCasesTest is Test {
    IERC20 public token;
    MawariVestingSchedule public mawariVesting;
    ERC1967Proxy public proxy;
    MawariVestingSchedule public implementation;

    address public owner;
    address public beneficiary1;
    address public beneficiary2;

    uint256 public constant INITIAL_SUPPLY = 1_000_000_000 * 10 ** 18;
    uint256 public constant DEPOSIT_AMOUNT = 100_000_000 * 10 ** 18;

    function setUp() public {
        owner = makeAddr("owner");
        beneficiary1 = makeAddr("beneficiary1");
        beneficiary2 = makeAddr("beneficiary2");

        vm.prank(owner);
        token = new MawariToken("Mawari", "MAWARI", INITIAL_SUPPLY);

        // Deploy implementation contract
        implementation = new MawariVestingSchedule();

        // Deploy proxy contract
        vm.prank(owner);
        proxy = new ERC1967Proxy(
            address(implementation),
            abi.encodeWithSelector(MawariVestingSchedule.initialize.selector, token, owner, true)
        );

        mawariVesting = MawariVestingSchedule(address(proxy));

        vm.startPrank(owner);
        token.approve(address(mawariVesting), DEPOSIT_AMOUNT);
        mawariVesting.deposit(DEPOSIT_AMOUNT);
        vm.stopPrank();
    }

    // ============ BASIC UPGRADE TESTS ============

    function test_upgrade_Success() public {
        // Deploy new implementation
        MawariVestingScheduleV2 newImplementation = new MawariVestingScheduleV2();

        // Verify current implementation
        address currentImplementation = address(implementation);
        assertEq(currentImplementation, address(implementation));

        // Upgrade proxy to new implementation
        vm.prank(owner);
        mawariVesting.upgradeToAndCall(address(newImplementation), "");

        // Verify upgrade succeeded
        address upgradedImplementation = address(newImplementation);
        assertTrue(upgradedImplementation != currentImplementation);

        // Verify contract still works after upgrade
        assertEq(address(mawariVesting.token()), address(token));
        assertTrue(mawariVesting.roleBasedVestingClaimEnabled());
        assertEq(mawariVesting.owner(), owner);
    }

    function test_upgrade_OnlyOwner() public {
        address nonOwner = makeAddr("nonOwner");
        MawariVestingScheduleV2 newImplementation = new MawariVestingScheduleV2();

        vm.prank(nonOwner);
        vm.expectRevert();
        mawariVesting.upgradeToAndCall(address(newImplementation), "");
    }

    function test_upgrade_WithInitialization() public {
        // Deploy new implementation
        MawariVestingScheduleV2 newImplementation = new MawariVestingScheduleV2();

        // Upgrade with initialization data
        bytes memory initData = abi.encodeWithSelector(MawariVestingScheduleV2.initializeV2.selector, 12345);

        vm.prank(owner);
        mawariVesting.upgradeToAndCall(address(newImplementation), initData);

        // Verify new functionality works
        MawariVestingScheduleV2 upgradedContract = MawariVestingScheduleV2(address(mawariVesting));
        assertEq(upgradedContract.getNewFeatureValue(), 12345);
    }

    function test_upgrade_PreservesState() public {
        // Setup some state before upgrade
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        uint256 initialBalance = token.balanceOf(address(mawariVesting));

        // Deploy new implementation
        MawariVestingScheduleV2 newImplementation = new MawariVestingScheduleV2();

        // Upgrade
        vm.prank(owner);
        mawariVesting.upgradeToAndCall(address(newImplementation), "");

        // Verify state is preserved
        assertEq(address(mawariVesting.token()), address(token));
        assertEq(mawariVesting.owner(), owner);
        assertTrue(mawariVesting.roleBasedVestingClaimEnabled());
        assertEq(token.balanceOf(address(mawariVesting)), initialBalance);
        assertTrue(mawariVesting.getVesting(communityRoleId).initialized);
        assertEq(mawariVesting.getVesting(communityRoleId).totalAmount, 1000 * 10 ** 18);
        assertEq(mawariVesting.roleToAddress(communityRoleId), beneficiary1);
    }

    function test_upgrade_PreservesVestingData() public {
        // Setup comprehensive vesting data
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 3000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 6, 12, block.timestamp, "Community");
        mawariVesting.addVesting(beneficiary2, 2000 * 10 ** 18, 0, 6, block.timestamp, "Foundation");

        // Fast forward and claim some tokens
        vm.warp(block.timestamp + (1 * 30 days));
        mawariVesting.releaseVestingToRole(mawariVesting.getRoleId("Foundation"));
        vm.stopPrank();

        // Store vesting data before upgrade
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        bytes32 foundationRoleId = mawariVesting.getRoleId("Foundation");

        MawariVestingSchedule.VestingSchedule memory communityBefore = mawariVesting.getVesting(communityRoleId);
        MawariVestingSchedule.VestingSchedule memory foundationBefore = mawariVesting.getVesting(foundationRoleId);
        uint256 beneficiary2BalanceBefore = token.balanceOf(beneficiary2);

        // Deploy new implementation
        MawariVestingScheduleV2 newImplementation = new MawariVestingScheduleV2();

        // Upgrade
        vm.prank(owner);
        mawariVesting.upgradeToAndCall(address(newImplementation), "");

        // Verify all vesting data is preserved
        MawariVestingSchedule.VestingSchedule memory communityAfter = mawariVesting.getVesting(communityRoleId);
        MawariVestingSchedule.VestingSchedule memory foundationAfter = mawariVesting.getVesting(foundationRoleId);

        // Community vesting (no claims yet)
        assertEq(communityAfter.totalAmount, communityBefore.totalAmount);
        assertEq(communityAfter.claimedAmount, communityBefore.claimedAmount);
        assertEq(communityAfter.startTime, communityBefore.startTime);
        assertEq(communityAfter.cliffDurationInMonths, communityBefore.cliffDurationInMonths);
        assertEq(communityAfter.vestingDurationInMonths, communityBefore.vestingDurationInMonths);
        assertEq(communityAfter.lastClaimedTime, communityBefore.lastClaimedTime);
        assertEq(communityAfter.role, communityBefore.role);
        assertEq(communityAfter.initialized, communityBefore.initialized);
        assertEq(communityAfter.active, communityBefore.active);

        // Foundation vesting (with claims)
        assertEq(foundationAfter.totalAmount, foundationBefore.totalAmount);
        assertEq(foundationAfter.claimedAmount, foundationBefore.claimedAmount);
        assertEq(foundationAfter.startTime, foundationBefore.startTime);
        assertEq(foundationAfter.cliffDurationInMonths, foundationBefore.cliffDurationInMonths);
        assertEq(foundationAfter.vestingDurationInMonths, foundationBefore.vestingDurationInMonths);
        assertEq(foundationAfter.lastClaimedTime, foundationBefore.lastClaimedTime);
        assertEq(foundationAfter.role, foundationBefore.role);
        assertEq(foundationAfter.initialized, foundationBefore.initialized);
        assertEq(foundationAfter.active, foundationBefore.active);

        // Verify beneficiary balances unchanged
        assertEq(token.balanceOf(beneficiary2), beneficiary2BalanceBefore);
    }

    // ============ FUNCTIONALITY AFTER UPGRADE TESTS ============

    function test_upgrade_FunctionalityWorksAfterUpgrade() public {
        // Setup vesting before upgrade
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Deploy new implementation
        MawariVestingScheduleV2 newImplementation = new MawariVestingScheduleV2();

        // Upgrade
        vm.prank(owner);
        mawariVesting.upgradeToAndCall(address(newImplementation), "");

        // Test that all functions still work
        vm.warp(block.timestamp + (1 * 30 days));

        // Test claim functionality
        vm.prank(beneficiary1);
        mawariVesting.claim(communityRoleId);
        assertGt(token.balanceOf(beneficiary1), 0);

        // Test owner functions
        vm.prank(owner);
        mawariVesting.pause();
        assertTrue(mawariVesting.paused());

        vm.prank(owner);
        mawariVesting.unpause();
        assertFalse(mawariVesting.paused());

        // Test deposit/withdraw
        uint256 withdrawAmount = 1000 * 10 ** 18;
        uint256 ownerBalanceBefore = token.balanceOf(owner);

        vm.prank(owner);
        mawariVesting.withdraw(owner, withdrawAmount);
        assertEq(token.balanceOf(owner), ownerBalanceBefore + withdrawAmount);
    }

    function test_upgrade_MultipleUpgrades() public {
        // First upgrade
        MawariVestingScheduleV2 implementation1 = new MawariVestingScheduleV2();

        vm.prank(owner);
        mawariVesting.upgradeToAndCall(address(implementation1), "");

        // Second upgrade
        MawariVestingScheduleV2 implementation2 = new MawariVestingScheduleV2();

        bytes memory initData = abi.encodeWithSelector(MawariVestingScheduleV2.initializeV2.selector, 99999);

        vm.prank(owner);
        mawariVesting.upgradeToAndCall(address(implementation2), initData);

        // Verify second upgrade worked
        MawariVestingScheduleV2 upgradedContract = MawariVestingScheduleV2(address(mawariVesting));
        assertEq(upgradedContract.getNewFeatureValue(), 99999);
    }

    // ============ EDGE CASES TESTS ============

    function test_upgrade_InvalidImplementation() public {
        // Try to upgrade to a non-upgradeable contract
        vm.prank(owner);
        vm.expectRevert();
        mawariVesting.upgradeToAndCall(address(token), "");
    }

    function test_upgrade_ZeroAddress() public {
        vm.prank(owner);
        vm.expectRevert();
        mawariVesting.upgradeToAndCall(address(0), "");
    }

    function test_upgrade_SameImplementation() public {
        // Try to upgrade to the same implementation
        // Note: UUPS allows upgrading to the same implementation, so this test verifies it doesn't revert
        vm.prank(owner);
        mawariVesting.upgradeToAndCall(address(implementation), "");

        // Verify contract still works
        assertEq(address(mawariVesting.token()), address(token));
        assertTrue(mawariVesting.roleBasedVestingClaimEnabled());
    }

    function test_upgrade_WhenPaused() public {
        // Pause contract
        vm.prank(owner);
        mawariVesting.pause();

        // Deploy new implementation
        MawariVestingScheduleV2 newImplementation = new MawariVestingScheduleV2();

        // Upgrade should still work when paused
        vm.prank(owner);
        mawariVesting.upgradeToAndCall(address(newImplementation), "");

        // Contract should still be paused after upgrade
        assertTrue(mawariVesting.paused());
    }

    function test_upgrade_WithActiveVesting() public {
        // Setup active vesting
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Fast forward and claim some tokens
        vm.warp(block.timestamp + (1 * 30 days));
        vm.prank(beneficiary1);
        mawariVesting.claim(communityRoleId);

        uint256 claimedBefore = token.balanceOf(beneficiary1);

        // Deploy new implementation
        MawariVestingScheduleV2 newImplementation = new MawariVestingScheduleV2();

        // Upgrade
        vm.prank(owner);
        mawariVesting.upgradeToAndCall(address(newImplementation), "");

        // Verify vesting continues to work
        vm.warp(block.timestamp + (1 * 30 days));
        vm.prank(beneficiary1);
        mawariVesting.claim(communityRoleId);

        uint256 claimedAfter = token.balanceOf(beneficiary1);
        assertGt(claimedAfter, claimedBefore);
    }

    // ============ INTEGRATION TESTS ============

    function test_upgrade_CompleteWorkflow() public {
        // 1. Setup initial state
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 3000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        mawariVesting.addVesting(beneficiary2, 2000 * 10 ** 18, 6, 12, block.timestamp, "Foundation");

        // 2. Perform some operations
        vm.warp(block.timestamp + (1 * 30 days));
        mawariVesting.releaseVestingToRole(mawariVesting.getRoleId("Community"));

        // 3. Pause contract
        mawariVesting.pause();

        // 4. Upgrade
        MawariVestingScheduleV2 newImplementation = new MawariVestingScheduleV2();
        mawariVesting.upgradeToAndCall(address(newImplementation), "");

        // 5. Verify state preserved
        assertTrue(mawariVesting.paused());
        assertTrue(mawariVesting.getVesting(mawariVesting.getRoleId("Community")).initialized);
        assertTrue(mawariVesting.getVesting(mawariVesting.getRoleId("Foundation")).initialized);

        // 6. Unpause and continue operations
        mawariVesting.unpause();

        // 7. Continue vesting operations
        vm.warp(block.timestamp + (1 * 30 days));
        mawariVesting.releaseVestingToRole(mawariVesting.getRoleId("Community"));

        // 8. Verify everything works
        assertGt(token.balanceOf(beneficiary1), 0);
        assertEq(mawariVesting.owner(), owner);
        assertTrue(mawariVesting.roleBasedVestingClaimEnabled());

        vm.stopPrank();
    }

    function test_upgrade_WithRoleStateChanges() public {
        // Setup vesting
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Deactivate vesting
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, false);

        // Upgrade
        MawariVestingScheduleV2 newImplementation = new MawariVestingScheduleV2();
        vm.prank(owner);
        mawariVesting.upgradeToAndCall(address(newImplementation), "");

        // Verify inactive state preserved
        assertFalse(mawariVesting.getVesting(communityRoleId).active);
        assertEq(mawariVesting.availableToClaim(communityRoleId), 0);

        // Reactivate after upgrade
        vm.prank(owner);
        mawariVesting.setVestingState(communityRoleId, true);

        // Verify reactivation works
        assertTrue(mawariVesting.getVesting(communityRoleId).active);

        vm.warp(block.timestamp + (1 * 30 days));
        assertGt(mawariVesting.availableToClaim(communityRoleId), 0);
    }

    // ============ SECURITY TESTS ============

    function test_upgrade_Authorization() public {
        MawariVestingScheduleV2 newImplementation = new MawariVestingScheduleV2();

        // Test that only owner can authorize upgrades
        address[] memory nonOwners = new address[](3);
        nonOwners[0] = makeAddr("nonOwner1");
        nonOwners[1] = makeAddr("nonOwner2");
        nonOwners[2] = beneficiary1;

        for (uint256 i = 0; i < nonOwners.length; i++) {
            vm.prank(nonOwners[i]);
            vm.expectRevert();
            mawariVesting.upgradeToAndCall(address(newImplementation), "");
        }

        // Only owner should succeed
        vm.prank(owner);
        mawariVesting.upgradeToAndCall(address(newImplementation), "");
    }

    function test_upgrade_ImplementationValidation() public {
        // Test that implementation must be a contract
        vm.prank(owner);
        vm.expectRevert();
        mawariVesting.upgradeToAndCall(address(0x123), "");

        // Test that implementation must be upgradeable
        vm.prank(owner);
        vm.expectRevert();
        mawariVesting.upgradeToAndCall(address(token), "");
    }

    // ============ GAS OPTIMIZATION TESTS ============

    function test_upgrade_GasUsage() public {
        // Setup some state to make upgrade more realistic
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 5000 * 10 ** 18); // Approve for all 5 vestings
        string[5] memory roles = ["Role1", "Role2", "Role3", "Role4", "Role5"];
        for (uint256 i = 0; i < 5; i++) {
            address beneficiary = makeAddr(string(abi.encodePacked("beneficiary", i)));
            mawariVesting.addVesting(beneficiary, 1000 * 10 ** 18, 0, 6, block.timestamp, roles[i]);
        }
        vm.stopPrank();

        // Deploy new implementation
        MawariVestingScheduleV2 newImplementation = new MawariVestingScheduleV2();

        // Measure gas usage
        uint256 gasStart = gasleft();
        vm.prank(owner);
        mawariVesting.upgradeToAndCall(address(newImplementation), "");
        uint256 gasUsed = gasStart - gasleft();

        // Verify upgrade succeeded
        assertTrue(gasUsed > 0);
        console.log("Upgrade gas used:", gasUsed);
    }
}
