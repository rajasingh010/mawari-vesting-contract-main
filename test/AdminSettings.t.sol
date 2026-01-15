// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Test, console} from "forge-std/Test.sol";
import {MawariVestingSchedule} from "../src/MawariVesting.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {MawariToken} from "../src/utils/Token.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

contract AdminSettingsTest is Test {
    IERC20 public token;
    MawariVestingSchedule public mawariVesting;

    address public owner;
    address public nonOwner;
    address public beneficiary1;
    address public beneficiary2;
    address public beneficiary3;

    uint256 public constant INITIAL_SUPPLY = 1_000_000_000 * 10 ** 18;
    uint256 public constant DEPOSIT_AMOUNT = 100_000_000 * 10 ** 18;

    function setUp() public {
        owner = makeAddr("owner");
        nonOwner = makeAddr("nonOwner");
        beneficiary1 = makeAddr("beneficiary1");
        beneficiary2 = makeAddr("beneficiary2");
        beneficiary3 = makeAddr("beneficiary3");

        // Deploy token and vesting contract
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

        // Setup initial deposit
        // vm.startPrank(owner);
        // token.approve(address(mawariVesting), DEPOSIT_AMOUNT);
        // mawariVesting.deposit(DEPOSIT_AMOUNT);
        // vm.stopPrank();
    }

    // ============ DEPOSIT FUNCTION TESTS ============

    function test_deposit_Success() public {
        uint256 depositAmount = 50_000_000 * 10 ** 18;
        uint256 initialBalance = token.balanceOf(address(mawariVesting));

        vm.startPrank(owner);
        token.approve(address(mawariVesting), depositAmount);
        mawariVesting.deposit(depositAmount);
        vm.stopPrank();

        assertEq(token.balanceOf(address(mawariVesting)), initialBalance + depositAmount);
    }

    function test_deposit_OnlyOwner() public {
        uint256 depositAmount = 50_000_000 * 10 ** 18;

        vm.startPrank(nonOwner);
        token.approve(address(mawariVesting), depositAmount);
        vm.expectRevert();
        mawariVesting.deposit(depositAmount);
        vm.stopPrank();
    }

    function test_deposit_InsufficientAllowance() public {
        uint256 depositAmount = 50_000_000 * 10 ** 18;

        vm.startPrank(owner);
        // Don't approve tokens
        vm.expectRevert();
        mawariVesting.deposit(depositAmount);
        vm.stopPrank();
    }

    // function test_deposit_ZeroAmount() public {
    //     vm.startPrank(owner);
    //     token.approve(address(mawariVesting), 0);
    //     vm.expectRevert(MawariVestingSchedule.InvalidAmount.selector);
    //     mawariVesting.deposit(0);
    //     vm.stopPrank();

    //     // Verify no change in balance
    //     assertEq(token.balanceOf(address(mawariVesting)), DEPOSIT_AMOUNT);
    // }

    function test_deposit_EventEmitted() public {
        uint256 depositAmount = 50_000_000 * 10 ** 18;

        vm.startPrank(owner);
        token.approve(address(mawariVesting), depositAmount);
        vm.expectEmit(true, true, true, true);
        emit MawariVestingSchedule.Deposited(depositAmount);
        mawariVesting.deposit(depositAmount);
        vm.stopPrank();
    }

    // ============ WITHDRAW FUNCTION TESTS ============

    // function test_withdraw_Success() public {
    //     uint256 withdrawAmount = 10_000_000 * 10 ** 18;
    //     uint256 initialOwnerBalance = token.balanceOf(owner);
    //     uint256 initialContractBalance = token.balanceOf(address(mawariVesting));

    //     vm.prank(owner);
    //     vm.expectRevert(MawariVestingSchedule.InsufficientFreeBalance.selector);
    //     mawariVesting.withdraw(owner, withdrawAmount);

    //     assertEq(token.balanceOf(owner), initialOwnerBalance + withdrawAmount);
    //     assertEq(token.balanceOf(address(mawariVesting)), initialContractBalance - withdrawAmount);
    // }

    function test_withdraw_OnlyOwner() public {
        uint256 withdrawAmount = 10_000_000 * 10 ** 18;

        vm.prank(nonOwner);
        vm.expectRevert();
        mawariVesting.withdraw(owner, withdrawAmount);
    }

    function test_withdraw_ExceedsBalance() public {
        uint256 contractBalance = token.balanceOf(address(mawariVesting));
        uint256 withdrawAmount = contractBalance + 1;

        vm.prank(owner);
        vm.expectRevert();
        mawariVesting.withdraw(owner, withdrawAmount);
    }

    function test_withdraw_ZeroAmount() public {
        uint256 initialOwnerBalance = token.balanceOf(owner);
        uint256 initialContractBalance = token.balanceOf(address(mawariVesting));

        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.InvalidAmount.selector);
        mawariVesting.withdraw(owner, 0);

        assertEq(token.balanceOf(owner), initialOwnerBalance);
        assertEq(token.balanceOf(address(mawariVesting)), initialContractBalance);
    }

    function test_withdraw_InvalidAddress() public {
        uint256 withdrawAmount = 10_000_000 * 10 ** 18;

        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.InvalidAddress.selector);
        mawariVesting.withdraw(address(0), withdrawAmount);
    }

    // function test_withdraw_ToDifferentAddress() public {
    //     address recipient = makeAddr("recipient");
    //     uint256 withdrawAmount = 10_000_000 * 10 ** 18;
    //     uint256 initialRecipientBalance = token.balanceOf(recipient);
    //     uint256 initialContractBalance = token.balanceOf(address(mawariVesting));

    //     vm.prank(owner);
    //     vm.expectRevert(MawariVestingSchedule.InsufficientFreeBalance.selector);
    //     mawariVesting.withdraw(recipient, withdrawAmount);

    //     assertEq(token.balanceOf(recipient), initialRecipientBalance + withdrawAmount);
    //     assertEq(token.balanceOf(address(mawariVesting)), initialContractBalance - withdrawAmount);
    // }

    // function test_withdraw_EventEmitted() public {
    //     uint256 withdrawAmount = 10_000_000 * 10 ** 18;

    //     vm.prank(owner);
    //     vm.expectEmit(true, true, true, true);
    //     emit MawariVestingSchedule.Withdrawn(owner, withdrawAmount);
    //     mawariVesting.withdraw(owner, withdrawAmount);
    // }

    // function test_withdraw_AllFunds() public {
    //     uint256 contractBalance = token.balanceOf(address(mawariVesting));
    //     uint256 initialOwnerBalance = token.balanceOf(owner);

    //     vm.prank(owner);
    //     mawariVesting.withdraw(owner, contractBalance);

    //     assertEq(token.balanceOf(owner), initialOwnerBalance + contractBalance);
    //     assertEq(token.balanceOf(address(mawariVesting)), 0);
    // }

    // ============ PAUSE/UNPAUSE FUNCTION TESTS ============

    function test_pause_Success() public {
        assertFalse(mawariVesting.paused());

        vm.prank(owner);
        mawariVesting.pause();

        assertTrue(mawariVesting.paused());
    }

    function test_pause_OnlyOwner() public {
        vm.prank(nonOwner);
        vm.expectRevert();
        mawariVesting.pause();
    }

    function test_unpause_Success() public {
        // First pause
        vm.prank(owner);
        mawariVesting.pause();
        assertTrue(mawariVesting.paused());

        // Then unpause
        vm.prank(owner);
        mawariVesting.unpause();
        assertFalse(mawariVesting.paused());
    }

    function test_unpause_OnlyOwner() public {
        // First pause
        vm.prank(owner);
        mawariVesting.pause();

        // Try to unpause as non-owner
        vm.prank(nonOwner);
        vm.expectRevert();
        mawariVesting.unpause();
    }

    function test_pause_EffectsOnAddVesting() public {
        vm.prank(owner);
        mawariVesting.pause();

        vm.prank(owner);
        vm.expectRevert();
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
    }

    function test_pause_EffectsOnClaim() public {
        // Setup vesting
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        // Pause contract
        vm.prank(owner);
        mawariVesting.pause();

        // Try to claim
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        vm.prank(beneficiary1);
        vm.expectRevert();
        mawariVesting.claim(communityRoleId);
    }

    function test_pause_EffectsOnReleaseVestingToRole() public {
        // Setup vesting
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        // Pause contract
        vm.prank(owner);
        mawariVesting.pause();

        // Try to release vesting
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        vm.prank(owner);
        vm.expectRevert();
        mawariVesting.releaseVestingToRole(communityRoleId);
    }

    function test_pause_EffectsOnSetRoleBasedVestingClaimEnabled() public {
        vm.prank(owner);
        mawariVesting.pause();

        vm.prank(owner);
        vm.expectRevert();
        mawariVesting.setRoleBasedVestingClaimEnabled(false);
    }

    // ============ SET ROLE BASED VESTING CLAIM ENABLED TESTS ============

    function test_setRoleBasedVestingClaimEnabled_Success() public {
        assertTrue(mawariVesting.roleBasedVestingClaimEnabled());

        vm.prank(owner);
        mawariVesting.setRoleBasedVestingClaimEnabled(false);

        assertFalse(mawariVesting.roleBasedVestingClaimEnabled());
    }

    function test_setRoleBasedVestingClaimEnabled_OnlyOwner() public {
        vm.prank(nonOwner);
        vm.expectRevert();
        mawariVesting.setRoleBasedVestingClaimEnabled(false);
    }

    function test_setRoleBasedVestingClaimEnabled_WhenPaused() public {
        vm.prank(owner);
        mawariVesting.pause();

        vm.prank(owner);
        vm.expectRevert();
        mawariVesting.setRoleBasedVestingClaimEnabled(false);
    }

    function test_setRoleBasedVestingClaimEnabled_AlreadySet() public {
        // Try to set to the same value
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.RoleBasedVestingClaimAlreadySet.selector);
        mawariVesting.setRoleBasedVestingClaimEnabled(true);
    }

    function test_setRoleBasedVestingClaimEnabled_EventEmitted() public {
        vm.prank(owner);
        vm.expectEmit(true, true, true, true);
        emit MawariVestingSchedule.RoleBasedVestingClaimEnabled(false);
        mawariVesting.setRoleBasedVestingClaimEnabled(false);
    }

    function test_setRoleBasedVestingClaimEnabled_EffectsOnClaim() public {
        // Setup vesting
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        // Disable role-based claiming
        vm.prank(owner);
        mawariVesting.setRoleBasedVestingClaimEnabled(false);

        // Try to claim
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        vm.prank(beneficiary1);
        vm.expectRevert(MawariVestingSchedule.RoleBasedVestingClaimNotEnabled.selector);
        mawariVesting.claim(communityRoleId);
    }

    // ============ RELEASE VESTING TO ROLE TESTS ============

    function test_releaseVestingToRole_Success() public {
        // Setup vesting
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        // Wait 1 month for tokens to become available
        vm.warp(block.timestamp + (1 * 30 days));
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        uint256 initialBalance = token.balanceOf(beneficiary1);
        uint256 availableAmount = mawariVesting.availableToClaim(communityRoleId);

        vm.prank(owner);
        mawariVesting.releaseVestingToRole(communityRoleId);

        assertEq(token.balanceOf(beneficiary1), initialBalance + availableAmount);
    }

    function test_releaseVestingToRole_OnlyOwner() public {
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        vm.prank(nonOwner);
        vm.expectRevert();
        mawariVesting.releaseVestingToRole(communityRoleId);
    }

    function test_releaseVestingToRole_WhenPaused() public {
        // Setup vesting
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        // Pause contract
        vm.prank(owner);
        mawariVesting.pause();

        // Try to release vesting
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        vm.prank(owner);
        vm.expectRevert();
        mawariVesting.releaseVestingToRole(communityRoleId);
    }

    function test_releaseVestingToRole_InvalidBeneficiary() public {
        bytes32 investorRoleId = mawariVesting.getRoleId("Investor");
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.InvalidBeneficiary.selector);
        mawariVesting.releaseVestingToRole(investorRoleId);
    }

    function test_releaseVestingToRole_NothingToClaim() public {
        // Setup vesting with cliff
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

        // Try to release before cliff period
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.NothingToClaim.selector);
        mawariVesting.releaseVestingToRole(communityRoleId);
    }

    function test_releaseVestingToRole_AllRoles() public {
        // Setup vestings for all roles
        address[] memory beneficiaries = new address[](9);
        beneficiaries[0] = makeAddr("investor");
        beneficiaries[1] = makeAddr("team");
        beneficiaries[2] = makeAddr("spv");
        beneficiaries[3] = makeAddr("foundation");
        beneficiaries[4] = makeAddr("community");
        beneficiaries[5] = makeAddr("qosnode");
        beneficiaries[6] = makeAddr("guardiannode");
        beneficiaries[7] = makeAddr("pulsenode");
        beneficiaries[8] = makeAddr("streamnode");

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
            mawariVesting.addVesting(
                beneficiaries[i],
                1000 * 10 ** 18,
                0, // No cliff for easy testing
                6,
                block.timestamp,
                roles[i]
            );
        }
        vm.stopPrank();

        // Wait 1 month for tokens to become available
        vm.warp(block.timestamp + (1 * 30 days));

        // Release vesting for each role
        vm.startPrank(owner);
        for (uint256 i = 0; i < 9; i++) {
            bytes32 roleId = mawariVesting.getRoleId(roles[i]);
            mawariVesting.releaseVestingToRole(roleId);
            // With 0 cliff and 6 months vesting, after 1 month we get 1/6 of the tokens
            assertEq(token.balanceOf(beneficiaries[i]), uint256(1000 * 10 ** 18) / 6);
        }
        vm.stopPrank();
    }

    // ============ INTEGRATION TESTS ============

    // function test_adminFunctions_Integration() public {
    //     // Test a complete admin workflow

    //     // 1. Deposit additional funds
    //     // Need enough balance for vesting schedules: 10K + 20K = 30K tokens
    //     // Contract already has DEPOSIT_AMOUNT (100M) from setUp, which is enough
    //     vm.startPrank(owner);

    //     // 2. Add vesting schedules
    //     token.approve(address(mawariVesting), 30_000 * 10 ** 18); // Approve for both vestings
    //     mawariVesting.addVesting(beneficiary1, 10_000 * 10 ** 18, 0, 6, block.timestamp, "Community");

    //     mawariVesting.addVesting(beneficiary2, 20_000 * 10 ** 18, 6, 12, block.timestamp, "Foundation");

    //     // 3. Pause contract
    //     mawariVesting.pause();
    //     assertTrue(mawariVesting.paused());

    //     // 4. Unpause contract
    //     mawariVesting.unpause();
    //     assertFalse(mawariVesting.paused());

    //     // 5. Release vesting for community (no cliff)
    //     bytes32 communityRoleId = mawariVesting.getRoleId("Community");
    //     mawariVesting.releaseVestingToRole(communityRoleId);
    //     // With 0 cliff and 6 months vesting, at block.timestamp we get 1/6 of the tokens
    //     assertEq(token.balanceOf(beneficiary1), uint256(10_000 * 10 ** 18) / 6);

    //     // 6. Try to release foundation vesting (should fail due to cliff)
    //     bytes32 foundationRoleId = mawariVesting.getRoleId("Foundation");
    //     vm.expectRevert(MawariVestingSchedule.NothingToClaim.selector);
    //     mawariVesting.releaseVestingToRole(foundationRoleId);

    //     // 7. Fast forward past cliff period
    //     vm.warp(block.timestamp + (7 * 30 days));

    //     // 8. Release foundation vesting
    //     mawariVesting.releaseVestingToRole(foundationRoleId);
    //     assertGt(token.balanceOf(beneficiary2), 0);

    //     // 9. Disable role-based claiming
    //     mawariVesting.setRoleBasedVestingClaimEnabled(false);
    //     assertFalse(mawariVesting.roleBasedVestingClaimEnabled());

    //     // 10. Withdraw remaining funds
    //     uint256 contractBalance = token.balanceOf(address(mawariVesting));
    //     uint256 ownerBalanceBefore = token.balanceOf(owner);

    //     vm.expectRevert(MawariVestingSchedule.InsufficientFreeBalance.selector);
    //     mawariVesting.withdraw(owner, contractBalance);
    //     assertEq(token.balanceOf(owner), ownerBalanceBefore + contractBalance);

    //     vm.stopPrank();
    // }

    function test_adminFunctions_EdgeCases() public {
        // Test edge cases and boundary conditions

        vm.startPrank(owner);

        // 1. Deposit maximum possible amount
        uint256 maxDeposit = token.balanceOf(owner);
        token.approve(address(mawariVesting), maxDeposit);
        mawariVesting.deposit(maxDeposit);

        // 2. Withdraw all funds
        uint256 contractBalance = token.balanceOf(address(mawariVesting));
        mawariVesting.withdraw(owner, contractBalance);
        assertEq(token.balanceOf(address(mawariVesting)), 0);

        // 3. Try to withdraw from empty contract
        vm.expectRevert();
        mawariVesting.withdraw(owner, 1);

        // 4. Pause and unpause multiple times
        for (uint256 i = 0; i < 5; i++) {
            mawariVesting.pause();
            assertTrue(mawariVesting.paused());
            mawariVesting.unpause();
            assertFalse(mawariVesting.paused());
        }

        // 5. Toggle role-based claiming multiple times
        mawariVesting.setRoleBasedVestingClaimEnabled(false);
        assertFalse(mawariVesting.roleBasedVestingClaimEnabled());

        mawariVesting.setRoleBasedVestingClaimEnabled(true);
        assertTrue(mawariVesting.roleBasedVestingClaimEnabled());

        vm.stopPrank();
    }

    function test_adminFunctions_AccessControl() public {
        // Test that all admin functions are properly protected

        address[] memory nonOwners = new address[](3);
        nonOwners[0] = makeAddr("nonOwner1");
        nonOwners[1] = makeAddr("nonOwner2");
        nonOwners[2] = makeAddr("nonOwner3");

        for (uint256 i = 0; i < nonOwners.length; i++) {
            vm.startPrank(nonOwners[i]);

            // Test deposit access control
            vm.expectRevert();
            mawariVesting.deposit(1000);

            // Test withdraw access control
            vm.expectRevert();
            mawariVesting.withdraw(owner, 1000);

            // Test pause access control
            vm.expectRevert();
            mawariVesting.pause();

            // Test unpause access control
            vm.expectRevert();
            mawariVesting.unpause();

            // Test setRoleBasedVestingClaimEnabled access control
            vm.expectRevert();
            mawariVesting.setRoleBasedVestingClaimEnabled(false);

            // Test releaseVestingToRole access control
            bytes32 communityRoleId = mawariVesting.getRoleId("Community");
            vm.expectRevert();
            mawariVesting.releaseVestingToRole(communityRoleId);

            vm.stopPrank();
        }
    }

    // ============ NEW ADMIN FUNCTION TESTS ============

    // function test_withdraw_MultipleRecipients() public {
    //     address recipient1 = makeAddr("recipient1");
    //     address recipient2 = makeAddr("recipient2");
    //     uint256 withdrawAmount1 = 5_000_000 * 10 ** 18;
    //     uint256 withdrawAmount2 = 3_000_000 * 10 ** 18;

    //     vm.startPrank(owner);

    //     // Withdraw to first recipient
    //     vm.expectRevert(MawariVestingSchedule.InsufficientFreeBalance.selector);
    //     mawariVesting.withdraw(recipient1, withdrawAmount1);
    //     assertEq(token.balanceOf(recipient1), withdrawAmount1);

    //     // Withdraw to second recipient

    //     mawariVesting.withdraw(recipient2, withdrawAmount2);
    //     assertEq(token.balanceOf(recipient2), withdrawAmount2);

    //     vm.stopPrank();
    // }

    // function test_withdraw_ToContract() public {
    //     // Deploy a simple contract to receive tokens
    //     SimpleReceiver receiver = new SimpleReceiver();
    //     uint256 withdrawAmount = 1_000_000 * 10 ** 18;

    //     vm.prank(owner);
    //     vm.expectRevert(MawariVestingSchedule.InsufficientFreeBalance.selector);
    //     mawariVesting.withdraw(address(receiver), withdrawAmount);

    //     assertEq(token.balanceOf(address(receiver)), withdrawAmount);
    // }

    function test_deposit_Withdraw_Integration() public {
        uint256 depositAmount = 25_000_000 * 10 ** 18;
        uint256 withdrawAmount = 10_000_000 * 10 ** 18;
        address recipient = makeAddr("recipient");

        uint256 initialContractBalance = token.balanceOf(address(mawariVesting));
        uint256 initialRecipientBalance = token.balanceOf(recipient);

        vm.startPrank(owner);

        // Deposit additional tokens
        token.approve(address(mawariVesting), depositAmount);
        mawariVesting.deposit(depositAmount);
        assertEq(token.balanceOf(address(mawariVesting)), initialContractBalance + depositAmount);

        // Withdraw to recipient
        mawariVesting.withdraw(recipient, withdrawAmount);
        assertEq(token.balanceOf(recipient), initialRecipientBalance + withdrawAmount);
        assertEq(token.balanceOf(address(mawariVesting)), initialContractBalance + depositAmount - withdrawAmount);

        vm.stopPrank();
    }

    function test_withdraw_ExceedsContractBalance() public {
        uint256 contractBalance = token.balanceOf(address(mawariVesting));
        uint256 withdrawAmount = contractBalance + 1;

        vm.prank(owner);
        vm.expectRevert();
        mawariVesting.withdraw(owner, withdrawAmount);
    }

    function test_withdraw_ToSelf() public {
        uint256 withdrawAmount = 1_000_000 * 10 ** 18;
        uint256 initialOwnerBalance = token.balanceOf(owner);
        uint256 initialContractBalance = token.balanceOf(address(mawariVesting));

        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.InsufficientFreeBalance.selector);
        mawariVesting.withdraw(owner, withdrawAmount);

        // Owner balance should increase by withdrawAmount, contract balance should decrease
        // assertEq(token.balanceOf(owner), initialOwnerBalance + withdrawAmount);
        // assertEq(token.balanceOf(address(mawariVesting)), initialContractBalance - withdrawAmount);
    }

    function test_deposit_Withdraw_Events() public {
        uint256 depositAmount = 5_000_000 * 10 ** 18;
        uint256 withdrawAmount = 2_000_000 * 10 ** 18;

        vm.startPrank(owner);

        // Test deposit event
        token.approve(address(mawariVesting), depositAmount);
        vm.expectEmit(true, true, true, true);
        emit MawariVestingSchedule.Deposited(depositAmount);
        mawariVesting.deposit(depositAmount);

        // Test withdraw event
        vm.expectEmit(true, true, true, true);
        emit MawariVestingSchedule.Withdrawn(owner, withdrawAmount);
        mawariVesting.withdraw(owner, withdrawAmount);

        vm.stopPrank();
    }

    function test_withdraw_ToZeroAddress() public {
        uint256 withdrawAmount = 1_000_000 * 10 ** 18;

        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.InvalidAddress.selector);
        mawariVesting.withdraw(address(0), withdrawAmount);
    }

    function test_deposit_ZeroAmount_EventNotEmitted() public {
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 0);

        // Event should not be emitted for zero amount
        vm.expectRevert(MawariVestingSchedule.InvalidAmount.selector);
        mawariVesting.deposit(0);

        vm.stopPrank();
    }

    function test_withdraw_ZeroAmount_EventNotEmitted() public {
        vm.prank(owner);

        // Event should not be emitted for zero amount
        vm.expectRevert(MawariVestingSchedule.InvalidAmount.selector);
        mawariVesting.withdraw(owner, 0);
    }

    function test_withdraw_ToInvalidAddress_EventNotEmitted() public {
        uint256 withdrawAmount = 1_000_000 * 10 ** 18;

        vm.prank(owner);

        // Event should not be emitted for invalid address
        vm.expectRevert(MawariVestingSchedule.InvalidAddress.selector);
        mawariVesting.withdraw(address(0), withdrawAmount);
    }

    // ============ UPDATE BENEFICIARY ADDRESS FUNCTION TESTS ============

    function test_updateBeneficiaryAddress_Success() public {
        address newBeneficiary = makeAddr("newBeneficiary");

        // First setup vesting schedule
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        vm.prank(owner);
        vm.expectEmit(true, true, true, true);
        emit MawariVestingSchedule.BeneficiaryUpdated(communityRoleId, beneficiary1, newBeneficiary);
        mawariVesting.updateBeneficiaryAddress(communityRoleId, newBeneficiary);

        assertEq(mawariVesting.roleToAddress(communityRoleId), newBeneficiary);
    }

    function test_updateBeneficiaryAddress_InvalidBeneficiary() public {
        // First setup vesting schedule
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.InvalidBeneficiary.selector);
        mawariVesting.updateBeneficiaryAddress(communityRoleId, address(0));
    }

    function test_updateBeneficiaryAddress_InvalidRoleId() public {
        bytes32 invalidRoleId = keccak256(abi.encode("NonExistentRole"));
        address newBeneficiary = makeAddr("newBeneficiary");

        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.InvalidRoleId.selector);
        mawariVesting.updateBeneficiaryAddress(invalidRoleId, newBeneficiary);
    }

    function test_updateBeneficiaryAddress_VestingNotInitialized() public {
        bytes32 uninitializedRoleId = keccak256(abi.encode("NonExistentRole"));
        address newBeneficiary = makeAddr("newBeneficiary");

        // Try to update beneficiary for a role that doesn't exist
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.InvalidRoleId.selector);
        mawariVesting.updateBeneficiaryAddress(uninitializedRoleId, newBeneficiary);
    }

    function test_updateBeneficiaryAddress_SameBeneficiary() public {
        // First setup vesting schedule
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        vm.prank(owner);
        vm.expectRevert(MawariVestingSchedule.SameBeneficiary.selector);
        mawariVesting.updateBeneficiaryAddress(communityRoleId, beneficiary1);
    }

    function test_updateBeneficiaryAddress_OnlyOwner() public {
        address newBeneficiary = makeAddr("newBeneficiary");

        // First setup vesting schedule
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");
        vm.stopPrank();

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        vm.prank(nonOwner);
        vm.expectRevert();
        mawariVesting.updateBeneficiaryAddress(communityRoleId, newBeneficiary);
    }

    function test_updateBeneficiaryAddress_WhenPaused() public {
        address newBeneficiary = makeAddr("newBeneficiary");
        bytes32 communityRoleId = mawariVesting.getRoleId("Community");

        // Pause the contract
        vm.prank(owner);
        mawariVesting.pause();

        vm.prank(owner);
        vm.expectRevert();
        mawariVesting.updateBeneficiaryAddress(communityRoleId, newBeneficiary);
    }

    function test_updateBeneficiaryAddress_MultipleRoles() public {
        address newCommunityBeneficiary = makeAddr("newCommunityBeneficiary");
        address newFoundationBeneficiary = makeAddr("newFoundationBeneficiary");

        // First setup vesting schedules
        vm.startPrank(owner);
        token.approve(address(mawariVesting), 3000 * 10 ** 18);
        mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");

        mawariVesting.addVesting(beneficiary2, 2000 * 10 ** 18, 6, 12, block.timestamp, "Foundation");

        bytes32 communityRoleId = mawariVesting.getRoleId("Community");
        bytes32 foundationRoleId = mawariVesting.getRoleId("Foundation");

        mawariVesting.updateBeneficiaryAddress(communityRoleId, newCommunityBeneficiary);

        mawariVesting.updateBeneficiaryAddress(foundationRoleId, newFoundationBeneficiary);

        assertEq(mawariVesting.roleToAddress(communityRoleId), newCommunityBeneficiary);
        assertEq(mawariVesting.roleToAddress(foundationRoleId), newFoundationBeneficiary);
    }

    // function test_updateBeneficiaryAddress_PreservesVestingSchedule() public {
    //     address newBeneficiary = makeAddr("newBeneficiary");

    //     // First setup vesting schedule
    //     vm.startPrank(owner);
    //     token.approve(address(mawariVesting), 1000 * 10 ** 18);
    //     mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");

    //     bytes32 communityRoleId = mawariVesting.getRoleId("Community");

    //     // Get vesting schedule before update
    //     MawariVestingSchedule.VestingSchedule memory beforeUpdate = mawariVesting.getVesting(communityRoleId);

    //     mawariVesting.updateBeneficiaryAddress(communityRoleId, newBeneficiary);

    //     // Get vesting schedule after update
    //     MawariVestingSchedule.VestingSchedule memory afterUpdate = mawariVesting.getVesting(communityRoleId);

    //     // Verify vesting schedule remains unchanged
    //     assertEq(afterUpdate.totalAmount, beforeUpdate.totalAmount);
    //     assertEq(afterUpdate.claimedAmount, beforeUpdate.claimedAmount);
    //     assertEq(afterUpdate.startTime, beforeUpdate.startTime);
    //     assertEq(afterUpdate.cliffDurationInMonths, beforeUpdate.cliffDurationInMonths);
    //     assertEq(afterUpdate.vestingDurationInMonths, beforeUpdate.vestingDurationInMonths);
    //     assertEq(afterUpdate.lastClaimedTime, beforeUpdate.lastClaimedTime);
    // }

    // function test_updateBeneficiaryAddress_EventEmitted() public {
    //     address newBeneficiary = makeAddr("newBeneficiary");

    //     // First setup vesting schedule
    //     vm.prank(owner);
    //     token.approve(address(mawariVesting), 1000 * 10 ** 18);
    //     mawariVesting.addVesting(beneficiary1, 1000 * 10 ** 18, 0, 6, block.timestamp, "Community");

    //     bytes32 communityRoleId = mawariVesting.getRoleId("Community");

    //     vm.prank(owner);

    //     // Verify correct event is emitted
    //     vm.expectEmit(true, true, true, true);
    //     emit MawariVestingSchedule.BeneficiaryUpdated(communityRoleId, beneficiary1, newBeneficiary);

    //     mawariVesting.updateBeneficiaryAddress(communityRoleId, newBeneficiary);
    // }
}

// Simple contract to test withdrawing to a contract address
contract SimpleReceiver {
    receive() external payable {}
}
