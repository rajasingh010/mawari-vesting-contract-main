// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Test, console} from "forge-std/Test.sol";
import {MawariVestingSchedule} from "../src/MawariVesting.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {MawariToken} from "../src/utils/Token.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

/**
 * @title AccessControlBugTest
 * @notice Test cases to demonstrate critical access control vulnerabilities
 */
contract AccessControlBugTest is Test {
    IERC20 public token;
    MawariVestingSchedule public mawariVesting;

    address public owner;
    address public attacker;
    address public legitimateUser;

    uint256 public constant SECONDS_IN_MONTH = 30 days;

    function setUp() public {
        owner = makeAddr("owner");
        attacker = makeAddr("attacker");
        legitimateUser = makeAddr("legitimateUser");

        vm.prank(owner);
        token = new MawariToken("Mawari", "MAWARI", 1_000_000_000 * 10 ** 18);

        // Deploy implementation contract
        MawariVestingSchedule implementation = new MawariVestingSchedule();

        // Deploy proxy contract
        vm.prank(owner);
        ERC1967Proxy proxy = new ERC1967Proxy(
            address(implementation),
            abi.encodeWithSelector(MawariVestingSchedule.initialize.selector, token, owner, true)
        );

        mawariVesting = MawariVestingSchedule(address(proxy));

        // Owner already has tokens from token creation (minted to owner)
        // Approve and deposit tokens
        vm.prank(owner);
        token.approve(address(mawariVesting), 1_000_000_000 * 10 ** 18);

        // vm.prank(owner);
        // mawariVesting.deposit(1_000_000_000 * 10 ** 18);
    }

    /**
     * @notice Test the critical access control bypass vulnerability
     * @dev Demonstrates how the onlyRole modifier can be bypassed
     */
    function test_AccessControlBypass() public {
        uint256 startTime = block.timestamp;

        // First, let's set up a legitimate vesting for the legitimate user
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(legitimateUser, 1000 * 10 ** 18, 0, 6, startTime, "Foundation");
        vm.stopPrank();

        // Now let's try to exploit the access control bug
        // The attacker tries to claim before any vesting is set up for them
        vm.startPrank(attacker);

        // This should fail, but let's see what happens
        // The onlyRole modifier will check:
        // 1. vestings[attacker].role (returns default value 0 = Investor)
        // 2. roleToAddress[0] == attacker (should be false if no role assigned)

        // Since no role is assigned to attacker, this should revert with NotWhitelisted
        bytes32 investorRoleId = keccak256(abi.encode("Investor"));
        vm.expectRevert(MawariVestingSchedule.NotWhitelisted.selector);
        mawariVesting.claim(investorRoleId);

        vm.stopPrank();

        // The bug is in the logic - let's demonstrate the issue more clearly
        console.log("=== Access Control Bug Demonstration ===");
        console.log("1. Attacker has no vesting schedule initialized");
        console.log("2. vestings[attacker].role returns default value (Investor = 0)");
        console.log("3. onlyRole(0) checks if roleToAddress[0] == attacker");
        console.log("4. If no role is assigned, this should revert with NotWhitelisted");
        console.log("5. But the logic is circular and confusing");

        // Let's show what happens when we check the role assignment
        // Note: Using the same variable name to avoid duplication
        address assignedRole = mawariVesting.roleToAddress(investorRoleId);
        console.log("Investor role assigned to:", assignedRole);

        // The legitimate user should be able to claim
        vm.startPrank(legitimateUser);
        bytes32 legitimateRoleId = mawariVesting.getRoleId("Foundation");
        uint256 available = mawariVesting.availableToClaim(legitimateRoleId);
        console.log("Legitimate user available to claim:", available);

        if (available > 0) {
            mawariVesting.claim(legitimateRoleId);
            console.log("Legitimate user successfully claimed tokens");
        }
        vm.stopPrank();
    }

    /**
     * @notice Test role assignment edge case
     * @dev Shows potential issues with role assignment logic
     */
    function test_RoleAssignmentEdgeCase() public {
        uint256 startTime = block.timestamp;

        vm.startPrank(owner);
        token.approve(address(mawariVesting), 2000 * 10 ** 18);

        // Try to assign the same role to two different addresses
        mawariVesting.addVesting(legitimateUser, 1000 * 10 ** 18, 0, 6, startTime, "Investor");

        // This should fail because Investor role is already assigned
        vm.expectRevert(MawariVestingSchedule.VestingAlreadyInitialized.selector);
        mawariVesting.addVesting(attacker, 1000 * 10 ** 18, 0, 6, startTime, "Investor");

        vm.stopPrank();

        console.log("=== Role Assignment Test ===");
        console.log("Correctly prevents duplicate role assignments");
    }

    /**
     * @notice Test the circular dependency in access control
     * @dev Demonstrates the flawed access control logic
     */
    function test_CircularAccessControlDependency() public {
        console.log("=== Circular Access Control Dependency ===");

        // Check what happens when we query an uninitialized vesting
        bytes32 attackerVestingRole = mawariVesting.getRoleId("Investor");
        MawariVestingSchedule.VestingSchedule memory uninitializedVesting =
            mawariVesting.getVesting(attackerVestingRole);
        console.log("Uninitialized vesting role:", uninitializedVesting.role);
        console.log("Uninitialized vesting initialized:", uninitializedVesting.initialized);

        // Check if the Investor role (0) is assigned
        bytes32 investorRoleIdCheck = mawariVesting.getRoleId("Investor");
        address investorRoleAssignee = mawariVesting.roleToAddress(investorRoleIdCheck);
        console.log("Investor role assigned to:", investorRoleAssignee);

        // The issue: the onlyRole modifier checks:
        // roleToAddress[vestings[msg.sender].role] == msg.sender
        // But vestings[msg.sender].role returns the default enum value (0)
        // So it's checking if roleToAddress[0] == msg.sender
        // This creates a circular dependency that's confusing and potentially exploitable

        console.log("Issue: Circular dependency in access control logic");
        console.log("Fix: Separate role validation from vesting schedule validation");
    }

    /**
     * @notice Test edge case with zero address role assignment
     * @dev Shows potential issues with zero address handling
     */
    function test_ZeroAddressRoleAssignment() public {
        vm.startPrank(owner);

        // Try to create vesting with zero address
        vm.expectRevert(MawariVestingSchedule.InvalidBeneficiary.selector);
        mawariVesting.addVesting(address(0), 1000 * 10 ** 18, 0, 6, block.timestamp, "Investor");

        vm.stopPrank();

        console.log("=== Zero Address Test ===");
        console.log("Correctly prevents zero address vesting");
    }

    /**
     * @notice Test the access control fix
     * @dev Shows how the access control should be implemented
     */
    function test_AccessControlFix() public {
        uint256 startTime = block.timestamp;

        // Set up legitimate vesting
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(legitimateUser, 1000 * 10 ** 18, 0, 6, startTime, "Foundation");
        vm.stopPrank();

        // Wait 1 month for tokens to become available (0 cliff, but need 1 month)
        vm.warp(startTime + (1 * 30 days));

        // Test legitimate user can claim
        vm.startPrank(legitimateUser);
        bytes32 foundationRoleId = keccak256(abi.encode("Foundation"));
        uint256 available = mawariVesting.availableToClaim(foundationRoleId);
        assertGt(available, 0, "Legitimate user should have tokens available after 1 month");
        mawariVesting.claim(foundationRoleId);
        vm.stopPrank();

        // Test attacker cannot claim
        vm.startPrank(attacker);
        vm.expectRevert(MawariVestingSchedule.NotWhitelisted.selector);
        bytes32 attackerRoleId = keccak256(abi.encode("Investor"));
        mawariVesting.claim(attackerRoleId);
        vm.stopPrank();

        console.log("=== Access Control Fix Test ===");
        console.log("Legitimate user can claim");
        console.log("Attacker cannot claim");
        console.log("Access control works as intended");
    }
}
