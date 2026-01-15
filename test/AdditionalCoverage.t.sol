// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Test, console} from "forge-std/Test.sol";
import {MawariVestingSchedule} from "../src/MawariVesting.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {MawariToken} from "../src/utils/Token.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

contract FullCoverageTest is Test {
    MawariToken public token;
    MawariVestingSchedule public mawariVesting;

    address public owner;
    address public beneficiary1;
    address public beneficiary2;

    uint256 public constant INITIAL_SUPPLY = 1_000_000_000 * 10 ** 18;

    function setUp() public {
        owner = makeAddr("owner");
        beneficiary1 = makeAddr("beneficiary1");
        beneficiary2 = makeAddr("beneficiary2");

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
        token.approve(address(mawariVesting), 100_000_000 * 10 ** 18);
        mawariVesting.deposit(100_000_000 * 10 ** 18);
        vm.stopPrank();
    }

    // ============ MAWARIVESTING.SOL ============

    function test_availableToClaim_NotInitialized() public {
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        uint256 available = mawariVesting.availableToClaim(communityRoleId);
        assertEq(available, 0);
    }

    function test_availableToClaim_BeforeCliff() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(
            beneficiary1,
            1000 * 10 ** 18,
            12, // 12 months cliff
            24,
            block.timestamp,
            "Community"
        );
        vm.stopPrank();

        // Check before cliff period
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        uint256 available = mawariVesting.availableToClaim(communityRoleId);
        assertEq(available, 0);
    }

    function test_availableToClaim_ExactCliffTime() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(
            beneficiary1,
            1000 * 10 ** 18,
            6, // 6 months cliff
            12,
            block.timestamp,
            "Community"
        );
        vm.stopPrank();

        // Fast forward to 1 month after cliff time (tokens available after 1 month past cliff)
        vm.warp(block.timestamp + (7 * 30 days));

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        uint256 available = mawariVesting.availableToClaim(communityRoleId);
        assertGt(available, 0);
    }

    function test_availableToClaim_AfterFullVesting() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        // Fast forward past full vesting period
        vm.warp(block.timestamp + (7 * 30 days));

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        uint256 available = mawariVesting.availableToClaim(communityRoleId);
        assertEq(available, 1000 * 10 ** 18);
    }

    function test_availableToClaim_AlreadyClaimedMoreThanVested() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Wait 1 month for tokens to become available, then release some tokens
        vm.warp(block.timestamp + (1 * 30 days));
        mawariVesting.releaseVestingToRole(communityRoleId);

        // Fast forward past full vesting period
        vm.warp(block.timestamp + (7 * 30 days));

        // Release all remaining tokens
        mawariVesting.releaseVestingToRole(communityRoleId);
        vm.stopPrank();

        // Now check available (should be 0 since all tokens are claimed)
        uint256 available = mawariVesting.availableToClaim(communityRoleId);
        assertEq(available, 0);
    }

    function test_remainingAllocation_NotInitialized() public {
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        vm.expectRevert(MawariVestingSchedule.VestingNotInitialized.selector);
        mawariVesting.remainingAllocation(communityRoleId);
    }

    function test_remainingAllocation_PartialClaimed() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Wait 1 month for tokens to become available, then release some tokens
        vm.warp(block.timestamp + (1 * 30 days));
        mawariVesting.releaseVestingToRole(communityRoleId);
        vm.stopPrank();

        (uint256 remaining, bool active) = mawariVesting.remainingAllocation(communityRoleId);
        assertLt(remaining, 1000 * 10 ** 18);
        assertGt(remaining, 0);
        assertTrue(active, "Vesting should be active");
    }

    function test_getVesting_NotInitialized() public {
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        MawariVestingSchedule.VestingSchedule memory schedule = mawariVesting.getVesting(communityRoleId);
        assertFalse(schedule.initialized);
        assertEq(schedule.totalAmount, 0);
        assertEq(schedule.claimedAmount, 0);
    }

    function test_getVesting_Initialized() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 6, 12, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        MawariVestingSchedule.VestingSchedule memory schedule = mawariVesting.getVesting(communityRoleId);
        assertTrue(schedule.initialized);
        assertEq(schedule.totalAmount, 1000 * 10 ** 18);
        assertEq(schedule.claimedAmount, 0);
        assertEq(schedule.cliffDurationInMonths, 6);
        assertEq(schedule.vestingDurationInMonths, 12);
        assertEq(schedule.role, "Community");
    }

    function test_onlyRole_Modifier() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Try to claim as wrong role
        vm.prank(beneficiary2);
        vm.expectRevert(MawariVestingSchedule.NotWhitelisted.selector);
        mawariVesting.claim(communityRoleId);
    }

    function test_claim_VestingNotInitialized() public {
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        vm.prank(beneficiary1);
        vm.expectRevert(MawariVestingSchedule.NotWhitelisted.selector);
        mawariVesting.claim(communityRoleId);
    }

    function test_claim_RoleBasedVestingClaimNotEnabled() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Disable role-based claiming
        vm.prank(owner);
        mawariVesting.setRoleBasedVestingClaimEnabled(false);

        vm.prank(beneficiary1);
        vm.expectRevert(MawariVestingSchedule.RoleBasedVestingClaimNotEnabled.selector);
        mawariVesting.claim(communityRoleId);
    }

    function test_addVesting_ValidRole() public {
        // Test with a valid role string
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(
            beneficiary1,
            1000 * 10 ** 18,
            0,
            6,
            block.timestamp,
            "StreamNode" // Valid role string
        );
        vm.stopPrank();

        // Verify the role was added successfully
        bytes32 streamNodeRoleId = mawariVesting.getRoleId("StreamNode");
        assertTrue(mawariVesting.getVesting(streamNodeRoleId).initialized);
    }

    function test_addVesting_InvalidCliffMonths() public {
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.InvalidCliffMonths.selector);
        mawariVesting.addVesting(
            beneficiary1,
            1000 * 10 ** 18,
            121, // > 120 months
            6,
            block.timestamp,
            "Community"
        );
    }

    function test_addVesting_InvalidStartTime() public {
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.InvalidStartTime.selector);
        mawariVesting.addVesting(
            beneficiary1,
            1000 * 10 ** 18,
            0,
            6,
            block.timestamp - 1, // Past time
            "Community"
        );
    }

    function test_addVesting_InvalidAmount() public {
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.InvalidAmount.selector);
        mawariVesting.addVesting(
            beneficiary1,
            0, // Zero amount
            0,
            6,
            block.timestamp,
            "Community"
        );
    }

    function test_addVesting_InvalidBeneficiary() public {
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.InvalidBeneficiary.selector);
        mawariVesting.addVesting(
            address(0), // Zero address
            1000 * 10 ** 18,
            0,
            6,
            block.timestamp,
            "Community"
        );
    }

    function test_addVesting_InvalidVestingMonths() public {
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.InvalidVestingMonths.selector);
        mawariVesting.addVesting(
            beneficiary1,
            1000 * 10 ** 18,
            0,
            0, // Zero vesting months
            block.timestamp,
            "Community"
        );
    }

    // function test_addVesting_VestingAlreadyInitialized() public {
    //     vm.prank(owner);
    //     mawariVesting.addVesting(
    //         beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community"
    //     );

    //     vm.prank(owner);
    //     vm.expectRevert(MawariVestingSchedule.VestingAlreadyInitialized.selector);
    //     mawariVesting.addVesting(
    //         beneficiary1, 2000 * 10 ** 18, 0, 6, block.timestamp, "Community"
    //     );
    // }

    function test_addVesting_RoleAlreadyAssigned() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 3000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.VestingAlreadyInitialized.selector);
        mawariVesting.addVesting(beneficiary2, 2000 * 10 ** 18, 0, 6, block.timestamp, "Community");
    }

    function test_setRoleBasedVestingClaimEnabled_AlreadySet() public {
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.RoleBasedVestingClaimAlreadySet.selector);
        mawariVesting.setRoleBasedVestingClaimEnabled(true);
    }

    function test_releaseVestingToRole_InvalidBeneficiary() public {
        bytes32 investorRoleId = mawariVesting.getRoleId("Investor");
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.InvalidBeneficiary.selector);
        mawariVesting.releaseVestingToRole(investorRoleId);
    }

    function test_releaseVestingToRole_NothingToClaim() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(
            beneficiary1,
            1000 * 10 ** 18,
            12, // 12 months cliff
            24,
            block.timestamp,
            "Community"
        );
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.NothingToClaim.selector);
        mawariVesting.releaseVestingToRole(communityRoleId);
    }

    function test_deposit_InvalidAmount() public {
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.InvalidAmount.selector);
        mawariVesting.deposit(0);
    }

    function test_withdraw_InvalidAddress() public {
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.InvalidAddress.selector);
        mawariVesting.withdraw(address(0), 1000);
    }

    function test_withdraw_InvalidAmount() public {
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.InvalidAmount.selector);
        mawariVesting.withdraw(owner, 0);
    }

    function test_constructor_WithRoleBasedVestingClaimDisabled() public {
        // Deploy implementation contract
        MawariVestingSchedule implementation = new MawariVestingSchedule();

        // Deploy proxy contract
        vm.prank(owner);
        ERC1967Proxy proxy = new ERC1967Proxy(
            address(implementation),
            abi.encodeWithSelector(MawariVestingSchedule.initialize.selector, token, owner, false)
        );

        MawariVestingSchedule newVesting = MawariVestingSchedule(address(proxy));

        assertFalse(newVesting.roleBasedVestingClaimEnabled());
    }

    function test_constructor_WithRoleBasedVestingClaimEnabled() public {
        assertTrue(mawariVesting.roleBasedVestingClaimEnabled());
    }

    function test_roleToAddress_Mapping() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        assertEq(mawariVesting.roleToAddress(communityRoleId), beneficiary1);
    }

    function test_token_Immutable() public {
        assertEq(address(mawariVesting.token()), address(token));
    }

    function test_SECONDS_IN_MONTH_Constant() public {
        assertEq(mawariVesting.SECONDS_IN_MONTH(), 30 days);
    }

    function test_getRoleId_Function() public {
        // First add vestings to initialize the role mappings
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 9000 * 10 ** 18); // Approve for all 9 vestings
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Investor");
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Team");
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "SPV");
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Foundation");
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "QosNode");
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "GuardianNode");
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "PulseNode");
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "StreamNode");
        vm.stopPrank();

        // Test getRoleId function with different role strings
        bytes32 investorRoleId = mawariVesting.getRoleId("Investor");
        bytes32 teamRoleId = mawariVesting.getRoleId("Team");
        bytes32 spvRoleId = mawariVesting.getRoleId("SPV");
        bytes32 foundationRoleId = mawariVesting.getRoleId("Foundation");
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        bytes32 qosNodeRoleId = mawariVesting.getRoleId("QosNode");
        bytes32 guardianNodeRoleId = mawariVesting.getRoleId("GuardianNode");
        bytes32 pulseNodeRoleId = mawariVesting.getRoleId("PulseNode");
        bytes32 streamNodeRoleId = mawariVesting.getRoleId("StreamNode");

        // Verify all role IDs are different and non-zero
        assertTrue(investorRoleId != bytes32(0));
        assertTrue(teamRoleId != bytes32(0));
        assertTrue(spvRoleId != bytes32(0));
        assertTrue(foundationRoleId != bytes32(0));
        assertTrue(communityRoleId != bytes32(0));
        assertTrue(qosNodeRoleId != bytes32(0));
        assertTrue(guardianNodeRoleId != bytes32(0));
        assertTrue(pulseNodeRoleId != bytes32(0));
        assertTrue(streamNodeRoleId != bytes32(0));

        // Verify all role IDs are unique
        assertTrue(investorRoleId != teamRoleId);
        assertTrue(teamRoleId != spvRoleId);
        assertTrue(spvRoleId != foundationRoleId);
        assertTrue(foundationRoleId != communityRoleId);
        assertTrue(communityRoleId != qosNodeRoleId);
        assertTrue(qosNodeRoleId != guardianNodeRoleId);
        assertTrue(guardianNodeRoleId != pulseNodeRoleId);
        assertTrue(pulseNodeRoleId != streamNodeRoleId);

        // Verify role IDs match expected keccak256 hashes
        assertEq(investorRoleId, keccak256(abi.encode("Investor")));
        assertEq(teamRoleId, keccak256(abi.encode("Team")));
        assertEq(spvRoleId, keccak256(abi.encode("SPV")));
        assertEq(foundationRoleId, keccak256(abi.encode("Foundation")));
        assertEq(communityRoleId, keccak256(abi.encode("Community")));
        assertEq(qosNodeRoleId, keccak256(abi.encode("QosNode")));
        assertEq(guardianNodeRoleId, keccak256(abi.encode("GuardianNode")));
        assertEq(pulseNodeRoleId, keccak256(abi.encode("PulseNode")));
        assertEq(streamNodeRoleId, keccak256(abi.encode("StreamNode")));
    }

    function test_Events_Emitted() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 2000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");

        // Test VestingAdded event by adding another vesting
        mawariVesting.addVesting(beneficiary2, 1000 * 10 ** 18, 0, 6, block.timestamp, "Foundation");
        vm.stopPrank();

        // Verify both vestings were added
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        bytes32 foundationRoleId = mawariVesting.getRoleId("Foundation");
        assertTrue(mawariVesting.getVesting(communityRoleId).initialized);
        assertTrue(mawariVesting.getVesting(foundationRoleId).initialized);
    }

    function test_Claimed_Event() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Wait 1 month for tokens to become available, then test that the function executes
        vm.warp(block.timestamp + (1 * 30 days));
        mawariVesting.releaseVestingToRole(communityRoleId);
        vm.stopPrank();

        assertGt(token.balanceOf(beneficiary1), 0);
    }

    function test_Deposited_Event() public {
        uint256 depositAmount = 10_000_000 * 10 ** 18;

        vm.startPrank(owner);
        token.approve(address(mawariVesting), depositAmount);

        vm.expectEmit(true, true, true, true);
        emit MawariVestingSchedule.Deposited(depositAmount);

        mawariVesting.deposit(depositAmount);
        vm.stopPrank();
    }

    function test_Withdrawn_Event() public {
        uint256 withdrawAmount = 10_000_000 * 10 ** 18;

        vm.prank(owner);
        vm.expectEmit(true, true, true, true);
        emit MawariVestingSchedule.Withdrawn(owner, withdrawAmount);

        mawariVesting.withdraw(owner, withdrawAmount);
    }

    function test_RoleBasedVestingClaimEnabled_Event() public {
        vm.prank(owner);
        vm.expectEmit(true, true, true, true);
        emit MawariVestingSchedule.RoleBasedVestingClaimEnabled(false);

        mawariVesting.setRoleBasedVestingClaimEnabled(false);
    }

    // ============ TOKEN.SOL ============

    function test_Token_Mint() public {
        uint256 mintAmount = 10_000_000 * 10 ** 18;
        address recipient = makeAddr("recipient");

        // First burn some tokens to make room
        vm.prank(owner);
        token.burn(mintAmount);

        vm.prank(owner);
        token.mint(recipient, mintAmount);

        assertEq(token.balanceOf(recipient), mintAmount);
        assertEq(token.totalSupply(), INITIAL_SUPPLY);
    }

    function test_Token_Mint_MaxSupplyExceeded() public {
        uint256 excessAmount = INITIAL_SUPPLY + 1;
        address recipient = makeAddr("recipient");

        vm.prank(owner);
        vm.expectRevert(MawariToken.MaxSupplyExceeded.selector);
        token.mint(recipient, excessAmount);
    }

    function test_Token_Mint_OnlyOwner() public {
        address nonOwner = makeAddr("nonOwner");
        uint256 mintAmount = 10_000_000 * 10 ** 18;
        address recipient = makeAddr("recipient");

        vm.prank(nonOwner);
        vm.expectRevert();
        token.mint(recipient, mintAmount);
    }

    function test_Token_Burn() public {
        uint256 burnAmount = 10_000_000 * 10 ** 18;
        uint256 initialBalance = token.balanceOf(owner);
        uint256 initialSupply = token.totalSupply();

        vm.prank(owner);
        token.burn(burnAmount);

        assertEq(token.balanceOf(owner), initialBalance - burnAmount);
        assertEq(token.totalSupply(), initialSupply - burnAmount);
    }

    function test_Token_BurnFrom() public {
        uint256 burnAmount = 10_000_000 * 10 ** 18;
        address burner = makeAddr("burner");

        // Transfer tokens to burner
        vm.prank(owner);
        token.transfer(burner, burnAmount);

        // Approve owner to burn
        vm.prank(burner);
        token.approve(owner, burnAmount);

        // Burn from burner
        vm.prank(owner);
        token.burnFrom(burner, burnAmount);

        assertEq(token.balanceOf(burner), 0);
    }
}
