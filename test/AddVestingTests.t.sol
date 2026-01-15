// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Test, console} from "forge-std/Test.sol";
import {MawariVestingSchedule} from "../src/MawariVesting.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {MawariToken} from "../src/utils/Token.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

interface IMawariVestingSchedule {
    struct VestingSchedule {
        uint256 totalAmount;
        uint256 claimedAmount;
        uint256 startTime;
        uint256 cliffDurationInMonths;
        uint256 vestingDurationInMonths;
        uint256 lastClaimedTime;
        string role;
        bool initialized;
    }

    function addVesting(
        address beneficiary,
        uint256 amount,
        uint8 cliffMonths,
        uint8 vestingMonths,
        uint256 startTime,
        string memory role
    ) external;
}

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

    function test_addVestingSchedule_ValidVesting() public {
        vm.warp(block.timestamp);
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(community, 1000 * 10 ** 18, 18, 18, block.timestamp, "Community");
        vm.stopPrank();

        vm.warp(block.timestamp + (36 * 30 days)); // 18 cliff + 18 vesting = 36 months total
        changePrank(community);
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        assertEq(mawariVesting.availableToClaim(communityRoleId), 1000 * 10 ** 18);
        mawariVesting.claim(communityRoleId);
        assertEq(token.balanceOf(community), 1000 * 10 ** 18);

        vm.warp(block.timestamp + (6 * 30 days));
        vm.expectRevert(MawariVestingSchedule.NothingToClaim.selector);
        mawariVesting.claim(communityRoleId);
    }

    function test_addVestingSchedule_VestingAlreadyInitialized() public {
        vm.warp(block.timestamp);

        // Test with StreamNode role to ensure it works
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(community, 1000 * 10 ** 18, 18, 18, block.timestamp, "StreamNode");
        vm.stopPrank();

        // Now test that we can't add another vesting for the same role
        vm.expectRevert(MawariVestingSchedule.VestingAlreadyInitialized.selector);
        vm.prank(owner);
        mawariVesting.addVesting(makeAddr("another"), 1000 * 10 ** 18, 18, 18, block.timestamp, "StreamNode");
    }

    function test_addVestingSchedule_ValidRoles() public {
        vm.warp(block.timestamp);

        // Test that all valid role strings work in addVesting
        address[] memory testAddresses = new address[](9);
        testAddresses[0] = makeAddr("investor");
        testAddresses[1] = makeAddr("team");
        testAddresses[2] = makeAddr("spv");
        testAddresses[3] = makeAddr("foundation");
        testAddresses[4] = makeAddr("community");
        testAddresses[5] = makeAddr("qosnode");
        testAddresses[6] = makeAddr("guardiannode");
        testAddresses[7] = makeAddr("pulsenode");
        testAddresses[8] = makeAddr("streamnode");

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

        // Test that all valid roles work
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 9000 * 10 ** 18); // Approve for all 9 vestings
        for (uint256 i = 0; i < 9; i++) {
            mawariVesting.addVesting(testAddresses[i], 1000 * 10 ** 18, 18, 18, block.timestamp, roles[i]);
        }
        vm.stopPrank();

        // Test roleToAddress using roleId
        assertEq(mawariVesting.roleToAddress(mawariVesting.getRoleId("Investor")), testAddresses[0]);
        assertEq(mawariVesting.roleToAddress(mawariVesting.getRoleId("Team")), testAddresses[1]);
        assertEq(mawariVesting.roleToAddress(mawariVesting.getRoleId("SPV")), testAddresses[2]);
        assertEq(mawariVesting.roleToAddress(mawariVesting.getRoleId("Foundation")), testAddresses[3]);
        assertEq(mawariVesting.roleToAddress(mawariVesting.getRoleId("Community")), testAddresses[4]);
        assertEq(mawariVesting.roleToAddress(mawariVesting.getRoleId("QosNode")), testAddresses[5]);
        assertEq(mawariVesting.roleToAddress(mawariVesting.getRoleId("GuardianNode")), testAddresses[6]);
        assertEq(mawariVesting.roleToAddress(mawariVesting.getRoleId("PulseNode")), testAddresses[7]);
        assertEq(mawariVesting.roleToAddress(mawariVesting.getRoleId("StreamNode")), testAddresses[8]);

        for (uint256 i = 0; i < 9; i++) {
            bytes32 roleId = mawariVesting.getRoleId(roles[i]);
            MawariVestingSchedule.VestingSchedule memory schedule = mawariVesting.getVesting(roleId);
            assertEq(schedule.totalAmount, 1000 * 10 ** 18);
            assertEq(schedule.claimedAmount, 0);
            assertEq(schedule.startTime, block.timestamp);
            assertEq(schedule.cliffDurationInMonths, 18);
            assertEq(schedule.vestingDurationInMonths, 18);
            assertEq(schedule.lastClaimedTime, block.timestamp);
            assertTrue(schedule.initialized);
        }
    }

    function test_addVestingSchedule_InvalidAmount() public {
        vm.warp(block.timestamp);
        vm.expectRevert(MawariVestingSchedule.InvalidAmount.selector);
        vm.prank(owner);
        mawariVesting.addVesting(community, 0, 18, 18, block.timestamp, "Community");
    }

    function test_addVestingSchedule_InvalidVestingMonths_c1() public {
        vm.warp(block.timestamp);
        vm.expectRevert(MawariVestingSchedule.InvalidVestingMonths.selector);
        vm.prank(owner);
        mawariVesting.addVesting(community, 1000 * 10 ** 18, 18, 0, block.timestamp, "Community");
    }

    function test_addVestingSchedule_InvalidVestingMonths_c2() public {
        vm.warp(block.timestamp);
        vm.expectRevert(MawariVestingSchedule.InvalidVestingMonths.selector);
        vm.prank(owner);
        mawariVesting.addVesting(community, 1000 * 10 ** 18, 18, 121, block.timestamp, "Community");
    }

    function test_addVestingSchedule_InvalidCliffMonths() public {
        vm.warp(block.timestamp);
        vm.expectRevert(MawariVestingSchedule.InvalidCliffMonths.selector);
        vm.prank(owner);
        mawariVesting.addVesting(community, 1000 * 10 ** 18, 121, 18, block.timestamp, "Community");
    }

    function test_addVestingSchedule_InvalidStartTime() public {
        vm.warp(block.timestamp);
        vm.expectRevert(MawariVestingSchedule.InvalidStartTime.selector);
        vm.prank(owner);
        mawariVesting.addVesting(community, 1000 * 10 ** 18, 18, 18, block.timestamp - 1, "Community");
    }

    function test_addVestingSchedule_InvalidBeneficiary() public {
        vm.warp(block.timestamp);
        vm.expectRevert(MawariVestingSchedule.InvalidBeneficiary.selector);
        vm.prank(owner);
        mawariVesting.addVesting(address(0), 1000 * 10 ** 18, 18, 18, block.timestamp, "Community");
    }

    function test_addVestingSchedule_InvalidRoleName() public {
        vm.warp(block.timestamp);

        // Test with empty role string
        vm.expectRevert(MawariVestingSchedule.InvalidRoleName.selector);
        vm.prank(owner);
        mawariVesting.addVesting(community, 1000 * 10 ** 18, 18, 18, block.timestamp, "");
    }

    function test_addVestingSchedule_RoleNameTooLong() public {
        vm.warp(block.timestamp);

        // Test with role string that exceeds MAX_ROLE_LENGTH (25 characters)
        string memory longRoleName = "ThisRoleNameIsWayTooLongForTheContractToAccept";

        vm.expectRevert(MawariVestingSchedule.RoleNameTooLong.selector);
        vm.prank(owner);
        mawariVesting.addVesting(community, 1000 * 10 ** 18, 18, 18, block.timestamp, longRoleName);
    }

    function test_getRoleId() public {
        vm.warp(block.timestamp);

        // Add a vesting to create a role
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 2000 * 10 ** 18); // Approve for both vestings
        mawariVesting.addVesting(community, 1000 * 10 ** 18, 18, 18, block.timestamp, "Community");
        vm.stopPrank();

        // Test getRoleId function
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        bytes32 expectedRoleId = keccak256(abi.encode("Community"));

        assertEq(communityRoleId, expectedRoleId);
        assertTrue(communityRoleId != bytes32(0));

        // Test that different roles have different IDs
        vm.prank(owner);
        mawariVesting.addVesting(team, 1000 * 10 ** 18, 18, 18, block.timestamp, "Team");

        bytes32 teamRoleId = mawariVesting.getRoleId("Team");
        assertTrue(teamRoleId != communityRoleId);
        assertEq(teamRoleId, keccak256(abi.encode("Team")));
    }
}
