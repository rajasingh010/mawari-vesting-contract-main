// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Test, console} from "forge-std/Test.sol";
import {MawariVestingSchedule} from "../src/MawariVesting.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {MawariToken} from "../src/utils/Token.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

contract ReleaseByOwnerTest is Test {
    IERC20 public token;

    address public owner;
    address public investor;
    address public team;
    address public node;
    address public spv;
    address public foundation;
    address public community;
    address public qosNode;
    address public guardianNode;
    address public pulseNode;
    address public streamNode;

    MawariVestingSchedule public mawariVesting;

    function setUp() public {
        owner = makeAddr("owner");
        investor = makeAddr("investor");
        team = makeAddr("team");
        node = makeAddr("node");
        spv = makeAddr("spv");
        foundation = makeAddr("foundation");
        community = makeAddr("community");
        qosNode = makeAddr("qosNode");
        guardianNode = makeAddr("guardianNode");
        pulseNode = makeAddr("pulseNode");
        streamNode = makeAddr("streamNode");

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

        vm.startPrank(owner);
        // token.approve(address(mawariVesting), 1000000000 * 10 ** 18);
        // mawariVesting.deposit(1000000000 * 10 ** 18);
        vm.stopPrank();
    }

    function test_releaseVestingToRole_ValidRelease() public {
        vm.warp(block.timestamp);
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(community, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        // Wait 1 month for tokens to become available
        vm.warp(block.timestamp + (1 * 30 days));
        uint256 initialBalance = token.balanceOf(community);
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        uint256 availableAmount = mawariVesting.availableToClaim(communityRoleId);

        vm.prank(owner);
        mawariVesting.releaseVestingToRole(communityRoleId);

        assertEq(token.balanceOf(community), initialBalance + availableAmount);
    }

    function test_releaseVestingToRole_InvalidRelease() public {
        vm.warp(block.timestamp);
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(community, 1000 * 10 ** 18, 12, 24, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        vm.expectRevert(MawariVestingSchedule.NothingToClaim.selector);
        vm.prank(owner);
        mawariVesting.releaseVestingToRole(communityRoleId);
    }

    function test_releaseVestingToRole_InvalidBeneficiary() public {
        bytes32 investorRoleId = mawariVesting.getRoleId("Investor");
        vm.expectRevert(MawariVestingSchedule.InvalidBeneficiary.selector);
        vm.prank(owner);
        mawariVesting.releaseVestingToRole(investorRoleId);
    }

    function test_releaseVestingToRole_OnlyOwner() public {
        address nonOwner = makeAddr("nonOwner");

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        vm.prank(nonOwner);
        vm.expectRevert();
        mawariVesting.releaseVestingToRole(communityRoleId);
    }

    function test_releaseVestingToRole_WhenPaused() public {
        vm.warp(block.timestamp);
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(community, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        vm.prank(owner);
        mawariVesting.pause();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        vm.expectRevert();
        vm.prank(owner);
        mawariVesting.releaseVestingToRole(communityRoleId);
    }

    function test_releaseVestingToRole_fullScenario() public {
        // Setup: Create vesting schedules for different roles with specified allocations
        uint256 startTime = block.timestamp;

        // Create vesting schedules with specified parameters
        vm.startPrank(owner);
        uint256 totalAmount = 270000000 * 10 ** 18 + 150000000 * 10 ** 18 + 140000000 * 10 ** 18 + 40000000 * 10 ** 18;
        token.approve(address(mawariVesting), totalAmount);

        // Investor: 27% allocation, 24 months vesting, 18 months cliff
        mawariVesting.addVesting(investor, 270000000 * 10 ** 18, 18, 24, startTime, "Investor");

        // Team: 15% allocation, 24 months vesting, 18 months cliff
        mawariVesting.addVesting(team, 150000000 * 10 ** 18, 18, 24, startTime, "Team");

        // Foundation: 14% allocation, 6 months vesting, 0 months cliff
        mawariVesting.addVesting(foundation, 140000000 * 10 ** 18, 0, 6, startTime, "Foundation");

        // Community: 4% allocation, 6 months vesting, 0 months cliff
        mawariVesting.addVesting(community, 40000000 * 10 ** 18, 0, 6, startTime, "Community");
        vm.stopPrank();

        // Test 1: Foundation and Community can be released after 1 month (0 cliff, but need 1 month for tokens)
        vm.warp(startTime + (1 * 30 days));
        bytes32 foundationRoleId = mawariVesting.getRoleId("Foundation");
        uint256 foundationAvailable = mawariVesting.availableToClaim(foundationRoleId);
        assertGt(foundationAvailable, 0, "Foundation should have tokens available after 1 month");
        vm.prank(owner);
        mawariVesting.releaseVestingToRole(foundationRoleId);
        assertEq(token.balanceOf(foundation), foundationAvailable, "Foundation should receive available tokens");

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        uint256 communityAvailable = mawariVesting.availableToClaim(communityRoleId);
        assertGt(communityAvailable, 0, "Community should have tokens available after 1 month");
        vm.prank(owner);
        mawariVesting.releaseVestingToRole(communityRoleId);
        assertEq(token.balanceOf(community), communityAvailable, "Community should receive available tokens");

        // Test 2: Investor and Team cannot be released before cliff period (18 months)
        bytes32 investorRoleId = mawariVesting.getRoleId("Investor");
        assertEq(
            mawariVesting.availableToClaim(investorRoleId), 0, "Investor should have no tokens available before cliff"
        );
        vm.expectRevert(MawariVestingSchedule.NothingToClaim.selector);
        vm.prank(owner);
        mawariVesting.releaseVestingToRole(investorRoleId);

        bytes32 teamRoleId = mawariVesting.getRoleId("Team");
        assertEq(mawariVesting.availableToClaim(teamRoleId), 0, "Team should have no tokens available before cliff");
        vm.expectRevert(MawariVestingSchedule.NothingToClaim.selector);
        vm.prank(owner);
        mawariVesting.releaseVestingToRole(teamRoleId);

        // Test 3: After 6 months, Foundation and Community can be released again
        vm.warp(startTime + (7 * 30 days));
        uint256 foundationAvailableAfterCliff = mawariVesting.availableToClaim(foundationRoleId);
        assertGt(foundationAvailableAfterCliff, 0, "Foundation should have tokens available after cliff");
        vm.prank(owner);
        mawariVesting.releaseVestingToRole(foundationRoleId);
        assertEq(token.balanceOf(foundation), 140000000e18, "Foundation should receive full allocation");

        uint256 communityAvailableAfterCliff = mawariVesting.availableToClaim(communityRoleId);
        assertGt(communityAvailableAfterCliff, 0, "Community should have tokens available after cliff");
        vm.prank(owner);
        mawariVesting.releaseVestingToRole(communityRoleId);
        assertEq(token.balanceOf(community), 40000000e18, "Community should receive full allocation");

        // Test 4: After 19 months (18 cliff + 1 month), Investor and Team can be released
        vm.warp(startTime + (19 * 30 days));

        uint256 investorAvailableAfterCliff = mawariVesting.availableToClaim(investorRoleId);
        assertGt(investorAvailableAfterCliff, 0, "Investor should have tokens available after cliff");
        vm.prank(owner);
        mawariVesting.releaseVestingToRole(investorRoleId);
        assertEq(token.balanceOf(investor), investorAvailableAfterCliff, "Investor should receive available tokens");

        uint256 teamAvailableAfterCliff = mawariVesting.availableToClaim(teamRoleId);
        assertGt(teamAvailableAfterCliff, 0, "Team should have tokens available after cliff");
        vm.prank(owner);
        mawariVesting.releaseVestingToRole(teamRoleId);
        assertEq(token.balanceOf(team), teamAvailableAfterCliff, "Team should receive available tokens");

        // Test 5: After full vesting period, all roles should have claimed their full allocation
        vm.warp(startTime + ((18 + 24) * 30 days)); // 42 months total

        uint256 investorRemaining = mawariVesting.availableToClaim(investorRoleId);
        console.log("Investor remaining", investorRemaining);
        if (investorRemaining > 0) {
            vm.prank(owner);
            mawariVesting.releaseVestingToRole(investorRoleId);
        }
        assertEq(token.balanceOf(investor), 270000000e18, "Investor should have full allocation");

        uint256 teamRemaining = mawariVesting.availableToClaim(teamRoleId);
        if (teamRemaining > 0) {
            vm.prank(owner);
            mawariVesting.releaseVestingToRole(teamRoleId);
        }
        assertEq(token.balanceOf(team), 150000000e18, "Team should have full allocation");

        // Verify total claimed matches expected allocations
        uint256 totalClaimed = token.balanceOf(investor) + token.balanceOf(team) + token.balanceOf(foundation)
            + token.balanceOf(community);
        uint256 expectedTotal = 600000000 * 10 ** 18; // 27% + 15% + 14% + 4% = 60%
        assertEq(totalClaimed, expectedTotal, "Total claimed should match expected allocations");
    }

    function test_releaseVestingToRole_AllRoles() public {
        // Setup vestings for all roles
        address[] memory beneficiaries = new address[](9);
        beneficiaries[0] = investor;
        beneficiaries[1] = team;
        beneficiaries[2] = spv;
        beneficiaries[3] = foundation;
        beneficiaries[4] = community;
        beneficiaries[5] = qosNode;
        beneficiaries[6] = guardianNode;
        beneficiaries[7] = pulseNode;
        beneficiaries[8] = streamNode;

        string[] memory roles = new string[](9);
        roles[0] = "Investor";
        roles[1] = "Team";
        roles[2] = "SPV";
        roles[3] = "Foundation";
        roles[4] = "Community";
        roles[5] = "QosNode";
        roles[6] = "GuardianNode";
        roles[7] = "PulseNode";
        roles[8] = "StreamNode";

        // Add vestings for all roles
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 9000 * 10 ** 18); // Approve for all 9 vestings
        for (uint256 i = 0; i < 9; i++) {
            mawariVesting.addVesting(beneficiaries[i], 1000 * 10 ** 18, 0, 6, block.timestamp, roles[i]);
        }
        vm.stopPrank();

        // Wait 1 month for tokens to become available
        vm.warp(block.timestamp + (1 * 30 days));

        // Release vesting for each role
        for (uint256 i = 0; i < 9; i++) {
            bytes32 roleId = mawariVesting.getRoleId(roles[i]);
            vm.prank(owner);
            mawariVesting.releaseVestingToRole(roleId);
            // With 0 cliff and 6 months vesting, after 1 month we get 1/6 of the tokens
            assertEq(token.balanceOf(beneficiaries[i]), uint256(1000 * 10 ** 18) / 6);
        }
    }

    function test_releaseVestingToRole_PartialRelease() public {
        vm.warp(block.timestamp);
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(community, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        // Wait 1 month for tokens to become available, then first release
        vm.warp(block.timestamp + (1 * 30 days));
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        vm.prank(owner);
        mawariVesting.releaseVestingToRole(communityRoleId);
        uint256 firstRelease = token.balanceOf(community);

        // Fast forward 1 month
        vm.warp(block.timestamp + (1 * 30 days));

        // Second release
        vm.prank(owner);
        mawariVesting.releaseVestingToRole(communityRoleId);
        uint256 secondRelease = token.balanceOf(community);

        assertGt(secondRelease, firstRelease, "Second release should be larger than first");
    }

    function test_releaseVestingToRole_EventEmitted() public {
        vm.warp(block.timestamp);
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(community, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        // Wait 1 month for tokens to become available
        vm.warp(block.timestamp + (1 * 30 days));
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        uint256 availableAmount = mawariVesting.availableToClaim(communityRoleId);
        (uint256 remaining, bool active) = mawariVesting.remainingAllocation(communityRoleId);
        assertTrue(active, "Vesting should be active");
        uint256 remainingAmount = remaining - availableAmount;

        vm.expectEmit(true, true, true, true);
        emit MawariVestingSchedule.Claimed(communityRoleId, community, availableAmount, remainingAmount);
        vm.prank(owner);
        mawariVesting.releaseVestingToRole(communityRoleId);
    }

    function test_releaseVestingToRole_MultipleReleases() public {
        vm.warp(block.timestamp);
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(community, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        uint256 totalReleased = 0;

        // Release multiple times over 6 months
        for (uint256 i = 0; i < 6; i++) {
            vm.warp(block.timestamp + (1 * 30 days));
            uint256 beforeBalance = token.balanceOf(community);

            // Check if there's anything to claim before attempting release
            uint256 availableToClaim = mawariVesting.availableToClaim(communityRoleId);
            if (availableToClaim > 0) {
                vm.prank(owner);
                mawariVesting.releaseVestingToRole(communityRoleId);
                uint256 afterBalance = token.balanceOf(community);
                totalReleased += (afterBalance - beforeBalance);
            }
        }

        assertEq(totalReleased, 1000 * 10 ** 18, "Total released should equal full allocation");
    }

    function test_releaseVestingToRole_AfterFullVesting() public {
        vm.warp(block.timestamp);
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(community, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        // Fast forward past full vesting period
        vm.warp(block.timestamp + (7 * 30 days));

        // Should be able to release full amount
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        vm.prank(owner);
        mawariVesting.releaseVestingToRole(communityRoleId);
        assertEq(token.balanceOf(community), 1000 * 10 ** 18, "Should receive full allocation");

        // Try to release again - should fail
        vm.expectRevert(MawariVestingSchedule.NothingToClaim.selector);
        vm.prank(owner);
        mawariVesting.releaseVestingToRole(communityRoleId);
    }
}
