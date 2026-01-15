// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Test, console} from "forge-std/Test.sol";
import {MawariVestingSchedule} from "../src/MawariVesting.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {MawariToken} from "../src/utils/Token.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

contract MawariVestingTest is Test {
    IERC20 public token;

    address public owner;
    address public investor;
    address public team;
    address public node;
    address public spv;
    address public foundation;
    address public community;

    MawariVestingSchedule public mawariVesting;

    function setUp() public {
        owner = makeAddr("owner");
        investor = makeAddr("investor");
        team = makeAddr("team");
        node = makeAddr("node");
        spv = makeAddr("spv");
        foundation = makeAddr("foundation");
        community = makeAddr("community");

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
        token.approve(address(mawariVesting), 1000000 * 10 ** 18);
        mawariVesting.deposit(1000000 * 10 ** 18);
        vm.stopPrank();
    }

    function test_claim_ValidClaim() public {
        vm.warp(block.timestamp);
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(community, 1000 * 10 ** 18, 18, 18, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        vm.startPrank(community);
        for (uint256 i = 0; i < 36; i++) {
            vm.warp(block.timestamp + (1 * 30 days));
            if (i < 18) {
                vm.expectRevert(MawariVestingSchedule.NothingToClaim.selector);
                mawariVesting.claim(communityRoleId);
            } else {
                mawariVesting.claim(communityRoleId);
            }
        }
        vm.stopPrank();
        assertEq(token.balanceOf(community), 1000 * 10 ** 18);
    }

    function test_claim_InvalidClaim() public {
        vm.warp(block.timestamp);
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(community, 1000 * 10 ** 18, 18, 18, block.timestamp, "Community");
        vm.stopPrank();
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        vm.prank(community);
        vm.expectRevert(MawariVestingSchedule.NothingToClaim.selector);
        mawariVesting.claim(communityRoleId);
    }

    function test_claim_InvalidClaim_RoleBasedVestingClaimNotEnabled() public {
        vm.warp(block.timestamp);
        vm.startPrank(owner);
        mawariVesting.setRoleBasedVestingClaimEnabled(false);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(community, 1000 * 10 ** 18, 18, 18, block.timestamp, "Community");
        vm.stopPrank();
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        vm.prank(community);
        vm.expectRevert(MawariVestingSchedule.RoleBasedVestingClaimNotEnabled.selector);
        mawariVesting.claim(communityRoleId);
    }

    function test_claim_fullScenario() public {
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

        // Test 1: Foundation and Community can claim after 1 month (0 cliff, but need 1 month for tokens)
        vm.warp(startTime + (1 * 30 days));
        bytes32 foundationRoleId = mawariVesting.getRoleId("Foundation");
        vm.startPrank(foundation);
        uint256 foundationAvailable = mawariVesting.availableToClaim(foundationRoleId);
        assertGt(foundationAvailable, 0, "Foundation should have tokens available after 1 month");
        mawariVesting.claim(foundationRoleId);
        vm.stopPrank();
        assertEq(token.balanceOf(foundation), foundationAvailable, "Foundation should receive available tokens");

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        vm.startPrank(community);
        uint256 communityAvailable = mawariVesting.availableToClaim(communityRoleId);
        assertGt(communityAvailable, 0, "Community should have tokens available after 1 month");
        mawariVesting.claim(communityRoleId);
        vm.stopPrank();
        assertEq(token.balanceOf(community), communityAvailable, "Community should receive available tokens");

        // Test 2: Investor and Team cannot claim before cliff period (18 months)
        bytes32 investorRoleId = mawariVesting.getRoleId("Investor");
        vm.startPrank(investor);
        assertEq(
            mawariVesting.availableToClaim(investorRoleId), 0, "Investor should have no tokens available before cliff"
        );
        vm.expectRevert(MawariVestingSchedule.NothingToClaim.selector);
        mawariVesting.claim(investorRoleId);
        vm.stopPrank();

        bytes32 teamRoleId = mawariVesting.getRoleId("Team");
        vm.startPrank(team);
        assertEq(mawariVesting.availableToClaim(teamRoleId), 0, "Team should have no tokens available before cliff");
        vm.expectRevert(MawariVestingSchedule.NothingToClaim.selector);
        mawariVesting.claim(teamRoleId);
        vm.stopPrank();

        // Test 3: After 6 months, Foundation and Community can claim more
        vm.warp(startTime + (6 * 30 days));
        vm.startPrank(foundation);
        uint256 foundationAvailableAfterCliff = mawariVesting.availableToClaim(foundationRoleId);
        assertGt(foundationAvailableAfterCliff, 0, "Foundation should have tokens available after cliff");
        mawariVesting.claim(foundationRoleId);
        vm.stopPrank();
        assertEq(token.balanceOf(foundation), 140000000e18, "Foundation should receive available tokens");

        vm.startPrank(community);
        uint256 communityAvailableAfterCliff = mawariVesting.availableToClaim(communityRoleId);
        assertGt(communityAvailableAfterCliff, 0, "Community should have tokens available after cliff");
        mawariVesting.claim(communityRoleId);
        vm.stopPrank();
        assertEq(token.balanceOf(community), 40000000e18, "Community should receive available tokens");

        // Test 3: After 19 months (18 cliff + 1 month), Investor and Team can start claiming
        vm.warp(startTime + (19 * 30 days));

        vm.startPrank(investor);
        uint256 investorAvailableAfterCliff = mawariVesting.availableToClaim(investorRoleId);
        assertGt(investorAvailableAfterCliff, 0, "Investor should have tokens available after cliff");
        mawariVesting.claim(investorRoleId);
        vm.stopPrank();
        assertEq(token.balanceOf(investor), investorAvailableAfterCliff, "Investor should receive available tokens");

        vm.startPrank(team);
        uint256 teamAvailableAfterCliff = mawariVesting.availableToClaim(teamRoleId);
        assertGt(teamAvailableAfterCliff, 0, "Team should have tokens available after cliff");
        mawariVesting.claim(teamRoleId);
        vm.stopPrank();
        assertEq(token.balanceOf(team), teamAvailableAfterCliff, "Team should receive available tokens");

        // Test 4: After full vesting period, all roles should have claimed their full allocation
        vm.warp(startTime + ((18 + 24) * 30 days)); // 18 cliff + 24 vesting = 42 months total for Investor and Team

        vm.startPrank(investor);
        uint256 investorRemaining = mawariVesting.availableToClaim(investorRoleId);
        console.log("Investor remaining", investorRemaining);
        if (investorRemaining > 0) {
            mawariVesting.claim(investorRoleId);
        }
        vm.stopPrank();
        assertEq(token.balanceOf(investor), 270000000e18, "Investor should have full allocation");

        vm.startPrank(team);
        uint256 teamRemaining = mawariVesting.availableToClaim(teamRoleId);
        if (teamRemaining > 0) {
            mawariVesting.claim(teamRoleId);
        }
        vm.stopPrank();
        assertEq(token.balanceOf(team), 150000000e18, "Team should have full allocation");

        // Verify total claimed matches expected allocations
        uint256 totalClaimed = token.balanceOf(investor) + token.balanceOf(team) + token.balanceOf(foundation)
            + token.balanceOf(community);
        uint256 expectedTotal = 600000000 * 10 ** 18; // 27% + 15% + 14% + 4% = 60%
        assertEq(totalClaimed, expectedTotal, "Total claimed should match expected allocations");
    }
}
