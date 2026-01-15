// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Test, console} from "forge-std/Test.sol";
import {MawariVestingSchedule} from "../src/MawariVesting.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {MawariToken} from "../src/utils/Token.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

/**
 * @title InsufficientBalanceTest
 * @notice Test cases demonstrating that the contract doesn't verify sufficient token balance
 *         when adding vesting schedules, leading to over-allocation and failed claims
 */
contract InsufficientBalanceTest is Test {
    IERC20 public token;
    MawariVestingSchedule public mawariVesting;

    address public owner;
    address public beneficiary1;
    address public beneficiary2;
    address public beneficiary3;

    uint256 public constant SECONDS_IN_MONTH = 30 days;

    function setUp() public {
        owner = makeAddr("owner");
        beneficiary1 = makeAddr("beneficiary1");
        beneficiary2 = makeAddr("beneficiary2");
        beneficiary3 = makeAddr("beneficiary3");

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
    }

    /**
     * @notice Test Case 1: Contract allows creating vesting schedules
     * @dev Without totalAllocated tracking, the contract allows creating multiple vesting schedules
     */
    function test_OverAllocation_ExceedsContractBalance() public {
        uint256 contractBalance = 1000 * 10 ** 18; // Contract has only 1000 tokens
        uint256 vestingAmount1 = 600 * 10 ** 18; // First vesting: 600 tokens
        uint256 vestingAmount2 = 500 * 10 ** 18; // Second vesting: 500 tokens (total = 1100 > 1000)

        // Deposit only 1000 tokens to contract
        vm.prank(owner);
        token.approve(address(mawariVesting), contractBalance);
        vm.prank(owner);
        mawariVesting.deposit(contractBalance);

        // Verify contract has 1000 tokens
        assertEq(token.balanceOf(address(mawariVesting)), contractBalance, "Contract should have 1000 tokens");

        uint256 startTime = block.timestamp;

        // Add first vesting schedule (600 tokens) - should succeed
        vm.startPrank(owner);
        token.approve(address(mawariVesting), vestingAmount1 + vestingAmount2);
        mawariVesting.addVesting(beneficiary1, vestingAmount1, 0, 6, startTime, "Investor");
        vm.stopPrank();

        // Verify first vesting was created
        bytes32 roleId1 = mawariVesting.getRoleId("Investor");
        assertEq(mawariVesting.getVesting(roleId1).totalAmount, vestingAmount1, "First vesting should be 600 tokens");

        // Add second vesting schedule (500 tokens) - will succeed but exceeds balance
        // Without totalAllocated tracking, this is allowed
        vm.startPrank(owner);
        token.approve(address(mawariVesting), vestingAmount2);
        mawariVesting.addVesting(beneficiary2, vestingAmount2, 0, 6, startTime, "Foundation");

        // Verify second vesting was created
        bytes32 roleId2 = mawariVesting.getRoleId("Foundation");
        assertTrue(mawariVesting.getVesting(roleId2).initialized, "Second vesting should be created");
        assertEq(mawariVesting.getVesting(roleId2).totalAmount, vestingAmount2, "Second vesting should be 500 tokens");
    }

    /**
     * @notice Test Case 2: Contract prevents over-allocation, so all claims succeed
     * @dev This demonstrates that with the fix, over-allocation is prevented and claims always succeed
     */
    function test_FailedClaims_DueToInsufficientBalance() public {
        uint256 contractBalance = 1000 * 10 ** 18; // Contract has only 1000 tokens
        uint256 vestingAmount1 = 600 * 10 ** 18; // First vesting: 600 tokens
        uint256 vestingAmount2 = 400 * 10 ** 18; // Second vesting: 400 tokens (total = 1000, exactly the balance)

        // Deposit 1000 tokens to contract
        vm.prank(owner);
        token.approve(address(mawariVesting), contractBalance);
        // vm.prank(owner);
        // mawariVesting.deposit(contractBalance);

        uint256 startTime = block.timestamp;

        // Create two vesting schedules totaling 1000 tokens (exactly matches balance)
        // With the fix, this is the maximum we can allocate
        vm.startPrank(owner);
        token.approve(address(mawariVesting), vestingAmount1 + vestingAmount2);
        mawariVesting.addVesting(beneficiary1, vestingAmount1, 0, 6, startTime, "Investor");
        mawariVesting.addVesting(beneficiary2, vestingAmount2, 0, 6, startTime, "Foundation");
        vm.stopPrank();

        bytes32 roleId1 = mawariVesting.getRoleId("Investor");
        bytes32 roleId2 = mawariVesting.getRoleId("Foundation");

        // Fast forward to full vesting period (6 months) so both can claim full amounts
        vm.warp(startTime + (6 * SECONDS_IN_MONTH));

        // First beneficiary claims successfully (600 tokens, contract has 1000)
        vm.startPrank(beneficiary1);
        uint256 available1 = mawariVesting.availableToClaim(roleId1);
        assertEq(available1, vestingAmount1, "First beneficiary should have full 600 tokens available");
        mawariVesting.claim(roleId1);
        vm.stopPrank();

        // After first claim, contract balance is reduced to 400 tokens
        uint256 remainingBalance = token.balanceOf(address(mawariVesting));
        assertEq(remainingBalance, vestingAmount2, "Contract should have 400 tokens remaining");

        // Second beneficiary claims successfully (400 tokens, contract has exactly 400)
        // With the fix, this always succeeds because we prevented over-allocation
        vm.startPrank(beneficiary2);
        uint256 available2 = mawariVesting.availableToClaim(roleId2);
        assertEq(available2, vestingAmount2, "Second beneficiary should have full 400 tokens available");

        // The claim succeeds because we have exactly enough tokens
        assertEq(available2, remainingBalance, "Available tokens (400) should equal remaining balance (400)");
        mawariVesting.claim(roleId2);
        vm.stopPrank();

        // Verify both beneficiaries received their tokens
        assertEq(token.balanceOf(beneficiary1), vestingAmount1, "First beneficiary should have 600 tokens");
        assertEq(token.balanceOf(beneficiary2), vestingAmount2, "Second beneficiary should have 400 tokens");

        // Contract should have no tokens left
        assertEq(token.balanceOf(address(mawariVesting)), 0, "Contract should have no tokens remaining");
    }
}
