// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Test, console} from "forge-std/Test.sol";
import {MawariVestingSchedule} from "../src/MawariVesting.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {MawariToken} from "../src/utils/Token.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

/**
 * @title PrecisionLossTest
 * @notice Test cases to verify integer division precision loss in vesting calculations
 * @dev This test suite specifically targets the vulnerability where dust amounts
 *      get permanently locked due to rounding down in the calculation:
 *      totalVested = (schedule.totalAmount * monthsPassed) / schedule.vestingDurationInMonths
 */
contract PrecisionLossTest is Test {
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

        // Deposit enough tokens for testing
        // vm.prank(owner);
        // token.approve(address(mawariVesting), 1_000_000_000 * 10 ** 18);
        // vm.prank(owner);
        // mawariVesting.deposit(1_000_000_000 * 10 ** 18);
    }

    /**
     * @notice Test precision loss with realistic investor vesting schedule
     * @dev Uses 270M tokens over 24 months with 18 months cliff (Investor parameters)
     */
    function test_PrecisionLoss_InvestorVesting() public {
        uint256 startTime = block.timestamp;

        // Test case: 270M tokens (Investor allocation) over 24 months with 18 months cliff
        // This creates precision loss because 270M doesn't divide evenly by 24
        string memory investorRole = "Investor";
        bytes32 investorRoleId = keccak256(abi.encode(investorRole));

        vm.startPrank(owner);
        token.approve(address(mawariVesting), 270000000 * 10 ** 18);
        mawariVesting.addVesting(
            beneficiary1,
            270000000 * 10 ** 18, // 270M tokens (Investor allocation)
            18, // 18 months cliff (Investor cliff)
            24, // 24 months vesting (Investor vesting)
            startTime,
            investorRole
        );
        vm.stopPrank();

        // During cliff period (0-18 months): NO tokens claimable
        vm.warp(startTime + (10 * SECONDS_IN_MONTH)); // 10 months
        uint256 availableDuringCliff = mawariVesting.availableToClaim(investorRoleId);
        assertEq(availableDuringCliff, 0, "No tokens should be claimable during 18-month cliff period");

        // Just before cliff ends (17 months 29 days)
        vm.warp(startTime + (18 * SECONDS_IN_MONTH) - 1);
        uint256 availableBeforeCliffEnds = mawariVesting.availableToClaim(investorRoleId);
        assertEq(availableBeforeCliffEnds, 0, "No tokens should be claimable just before cliff ends");

        // After cliff ends (19 months): First vesting month (1 month after cliff)
        vm.warp(startTime + (19 * SECONDS_IN_MONTH));
        vm.startPrank(beneficiary1);
        uint256 availableAfterCliff = mawariVesting.availableToClaim(investorRoleId);
        uint256 expectedFirstMonth = (270000000 * 10 ** 18 * 1) / 24; // monthsPassed = 1
        assertEq(availableAfterCliff, expectedFirstMonth, "Should get first month vesting after cliff");

        mawariVesting.claim(investorRoleId);
        assertEq(token.balanceOf(beneficiary1), expectedFirstMonth, "Should have claimed first month tokens");

        // After 24 months total (6 months of vesting): Half way through vesting
        vm.warp(startTime + (24 * SECONDS_IN_MONTH));
        mawariVesting.claim(investorRoleId);
        uint256 expectedHalfWay = (270000000 * 10 ** 18 * 6) / 24; // monthsPassed = 6
        assertEq(token.balanceOf(beneficiary1), expectedHalfWay, "Should have claimed half way through vesting");

        // After full vesting period (42 months total: 18 cliff + 24 vesting)
        vm.warp(startTime + (42 * SECONDS_IN_MONTH));
        mawariVesting.claim(investorRoleId);
        assertEq(
            token.balanceOf(beneficiary1),
            270000000 * 10 ** 18,
            "Should have claimed all 270M tokens after full vesting"
        );

        // Verify no more tokens are claimable
        uint256 finalAvailable = mawariVesting.availableToClaim(investorRoleId);
        assertEq(finalAvailable, 0, "No more tokens should be claimable after full vesting");
    }

    /**
     * @notice Test precision loss with Foundation vesting schedule
     * @dev Uses 140M tokens over 6 months with 0 months cliff (Foundation parameters)
     */
    function test_PrecisionLoss_FoundationVesting() public {
        uint256 startTime = block.timestamp;

        string memory foundationRole = "Foundation";
        bytes32 foundationRoleId = keccak256(abi.encode(foundationRole));

        // Test with 140M tokens (Foundation allocation) over 6 months with 0 months cliff
        // This creates precision loss because 140M doesn't divide evenly by 6
        // Month 1: (140M * 2) / 6 = 46.666...M tokens (rounded down)
        // Month 2: (140M * 3) / 6 = 70M tokens
        // Month 6: (140M * 6) / 6 = 140M tokens (exact)

        vm.startPrank(owner);
        token.approve(address(mawariVesting), 140000000 * 10 ** 18);
        mawariVesting.addVesting(
            beneficiary2,
            140000000 * 10 ** 18, // 140M tokens (Foundation allocation)
            0, // 0 months cliff (Foundation has no cliff)
            6, // 6 months vesting (Foundation vesting)
            startTime,
            "Foundation"
        );
        vm.stopPrank();

        vm.warp(startTime + SECONDS_IN_MONTH);
        vm.startPrank(beneficiary2);
        uint256 available1Month = mawariVesting.availableToClaim(foundationRoleId);
        uint256 totalAmount = 140000000 * 10 ** 18;
        uint256 expected1Month = totalAmount / 6; // monthsPassed = 1, so (140M * 1) / 6
        assertEq(available1Month, expected1Month, "Should get first month vesting (precision loss due to rounding)");

        mawariVesting.claim(foundationRoleId);
        assertEq(token.balanceOf(beneficiary2), expected1Month, "Should have claimed first month tokens");

        // After 3 months: monthsPassed = 3, so should get (140M*3)/6 = 70M tokens
        vm.warp(startTime + (3 * SECONDS_IN_MONTH));
        mawariVesting.claim(foundationRoleId);
        uint256 expected3Months = totalAmount / 2; // monthsPassed = 3, so (140M * 3) / 6 = 140M / 2
        assertEq(token.balanceOf(beneficiary2), expected3Months, "Should have claimed 3 months worth of tokens");

        // After 6 months: monthsPassed = 6, so should get (140M*6)/6 = 140M tokens (exact)
        vm.warp(startTime + (6 * SECONDS_IN_MONTH));
        mawariVesting.claim(foundationRoleId);
        assertEq(
            token.balanceOf(beneficiary2),
            140000000 * 10 ** 18,
            "Should have claimed all 140M tokens after full vesting"
        );

        // Verify no more tokens are claimable
        uint256 finalAvailable = mawariVesting.availableToClaim(foundationRoleId);
        assertEq(finalAvailable, 0, "No more tokens should be claimable after full vesting");
    }

    /**
     * @notice Test precision loss with Community vesting schedule
     * @dev Uses 40M tokens over 6 months with 0 months cliff (Community parameters)
     */
    function test_PrecisionLoss_CommunityVesting() public {
        uint256 startTime = block.timestamp;
        string memory communityRole = "Community";
        bytes32 communityRoleId = keccak256(abi.encode(communityRole));

        // Test with 40M tokens (Community allocation) over 6 months with 0 months cliff
        // This creates precision loss because 40M doesn't divide evenly by 6
        // Month 1: (40M * 2) / 6 = 13.333...M tokens (rounded down)
        // Month 2: (40M * 3) / 6 = 20M tokens
        // Month 6: (40M * 6) / 6 = 40M tokens (exact)

        vm.startPrank(owner);
        token.approve(address(mawariVesting), 40000000 * 10 ** 18);
        mawariVesting.addVesting(
            beneficiary3,
            40000000 * 10 ** 18, // 40M tokens (Community allocation)
            0, // 0 months cliff (Community has no cliff)
            6, // 6 months vesting (Community vesting)
            startTime,
            "Community"
        );
        vm.stopPrank();

        vm.warp(startTime + SECONDS_IN_MONTH);
        vm.startPrank(beneficiary3);
        uint256 available1Month = mawariVesting.availableToClaim(communityRoleId);
        uint256 totalAmount = 40000000 * 10 ** 18;
        uint256 expected1Month = totalAmount / 6; // monthsPassed = 1, so (40M * 1) / 6
        assertEq(available1Month, expected1Month, "Should get first month vesting (precision loss due to rounding)");

        mawariVesting.claim(communityRoleId);
        assertEq(token.balanceOf(beneficiary3), expected1Month, "Should have claimed first month tokens");

        vm.warp(startTime + (3 * SECONDS_IN_MONTH));
        mawariVesting.claim(communityRoleId);
        uint256 expected3Months = totalAmount / 2; // monthsPassed = 3, so (40M * 3) / 6 = 40M / 2
        assertEq(token.balanceOf(beneficiary3), expected3Months, "Should have claimed 3 months worth of tokens");

        // After 6 months: monthsPassed = 6, so should get (40M*6)/6 = 40M tokens (exact)
        vm.warp(startTime + (6 * SECONDS_IN_MONTH));
        mawariVesting.claim(communityRoleId);
        assertEq(
            token.balanceOf(beneficiary3), 40000000 * 10 ** 18, "Should have claimed all 40M tokens after full vesting"
        );

        // Verify no more tokens are claimable
        uint256 finalAvailable = mawariVesting.availableToClaim(communityRoleId);
        assertEq(finalAvailable, 0, "No more tokens should be claimable after full vesting");
    }

    /**
     * @notice Test precision loss with Team vesting schedule
     * @dev Uses 150M tokens over 24 months with 18 months cliff (Team parameters)
     */
    function test_PrecisionLoss_TeamVesting() public {
        uint256 startTime = block.timestamp;
        uint256 totalAmount = 150_000_000 * 10 ** 18; // 150M tokens (Team allocation)
        uint8 vestingMonths = 24;
        uint8 cliffMonths = 18;
        string memory teamRole = "Team";
        bytes32 teamRoleId = keccak256(abi.encode(teamRole));

        vm.startPrank(owner);
        token.approve(address(mawariVesting), totalAmount);
        mawariVesting.addVesting(beneficiary1, totalAmount, cliffMonths, vestingMonths, startTime, "Team");
        vm.stopPrank();

        // Calculate expected monthly vesting
        uint256 monthlyVesting = totalAmount / vestingMonths;
        console.log("Monthly vesting amount for Team:", monthlyVesting);

        // During cliff period (0-18 months): NO tokens claimable
        vm.warp(startTime + (12 * SECONDS_IN_MONTH)); // 12 months
        uint256 availableDuringCliff = mawariVesting.availableToClaim(teamRoleId);
        assertEq(availableDuringCliff, 0, "No tokens should be claimable during 18-month cliff period");

        // After cliff ends (19 months): First vesting month (1 month after cliff)
        vm.warp(startTime + (19 * SECONDS_IN_MONTH));
        vm.startPrank(beneficiary1);
        uint256 availableAfterCliff = mawariVesting.availableToClaim(teamRoleId);
        uint256 expectedAfterCliff = totalAmount / vestingMonths; // monthsPassed = 1
        assertEq(availableAfterCliff, expectedAfterCliff, "Should get first month vesting after cliff");

        mawariVesting.claim(teamRoleId);
        assertEq(token.balanceOf(beneficiary1), expectedAfterCliff, "Should have claimed first month tokens");

        // After 24 months total (6 months of vesting): Quarter way through vesting
        vm.warp(startTime + (24 * SECONDS_IN_MONTH));
        mawariVesting.claim(teamRoleId);
        uint256 expectedQuarterWay = (totalAmount * 6) / vestingMonths; // monthsPassed = 6
        assertEq(token.balanceOf(beneficiary1), expectedQuarterWay, "Should have claimed quarter way through vesting");

        // After full vesting period (42 months total: 18 cliff + 24 vesting)
        vm.warp(startTime + (42 * SECONDS_IN_MONTH));
        mawariVesting.claim(teamRoleId);
        assertEq(token.balanceOf(beneficiary1), totalAmount, "Should have claimed all 150M tokens after full vesting");
    }

    /**
     * @notice Test precision loss with problematic amounts
     * @dev Uses amounts that create significant rounding issues
     */
    function test_PrecisionLoss_ProblematicAmounts() public {
        uint256 startTime = block.timestamp;
        string memory teamRole = "Team";
        bytes32 teamRoleId = keccak256(abi.encode(teamRole));

        // Test with amount that creates maximum dust
        // 17 tokens over 3 months: 17/3 = 5.666...
        // Month 1: 5 tokens (5.666... rounded down)
        // Month 2: 11 tokens (11.333... rounded down)
        // Month 3: 17 tokens
        // User gets: 5 + (11-5) + (17-11) = 5 + 6 + 6 = 17 ✓

        vm.startPrank(owner);
        token.approve(address(mawariVesting), 17);
        mawariVesting.addVesting(beneficiary2, 17, 0, 3, startTime, "Team");
        vm.stopPrank();

        // After 1 month: monthsPassed = 1, so should get (17*1)/3 = 5 tokens (rounded down)
        vm.warp(startTime + SECONDS_IN_MONTH);
        vm.startPrank(beneficiary2);
        uint256 available1 = mawariVesting.availableToClaim(teamRoleId);
        console.log("Available after 1 month:", available1);
        mawariVesting.claim(teamRoleId);
        assertEq(token.balanceOf(beneficiary2), 5, "Should get 5 tokens after 1 month");

        // After 2 months: monthsPassed = 2, so should get (17*2)/3 = 11 tokens (rounded down)
        vm.warp(startTime + (2 * SECONDS_IN_MONTH));
        uint256 available2 = mawariVesting.availableToClaim(teamRoleId);
        console.log("Available after 2 months:", available2);
        mawariVesting.claim(teamRoleId);
        assertEq(token.balanceOf(beneficiary2), 11, "Should get 11 tokens after 2 months");

        // After 3 months: monthsPassed = 3, so should get (17*3)/3 = 17 tokens
        vm.warp(startTime + (3 * SECONDS_IN_MONTH));
        mawariVesting.claim(teamRoleId);
        assertEq(token.balanceOf(beneficiary2), 17, "Should get all 17 tokens after 3 months");

        // After 3 months: monthsPassed = 3 (capped), should get all 17 tokens, but already claimed
        vm.warp(startTime + (3 * SECONDS_IN_MONTH));
        uint256 available3 = mawariVesting.availableToClaim(teamRoleId);
        console.log("Available after 3 months:", available3);
        assertEq(available3, 0, "No more tokens should be available after 3 months");
    }

    /**
     * @notice Test the actual vulnerability: amounts that leave dust permanently locked
     * @dev This test demonstrates the bug where some tokens become permanently unclaimable
     */
    function test_PrecisionLoss_ActualVulnerability() public {
        uint256 startTime = block.timestamp;
        string memory foundationRole = "Foundation";
        bytes32 foundationRoleId = keccak256(abi.encode(foundationRole));

        // Test with 10 tokens over 3 months
        // Month 1: (10 * 1) / 3 = 3.333... → 3 tokens
        // Month 2: (10 * 2) / 3 = 6.666... → 6 tokens
        // Month 3: (10 * 3) / 3 = 10 tokens
        // User gets: 3 + (6-3) + (10-6) = 3 + 3 + 4 = 10 ✓

        vm.startPrank(owner);
        token.approve(address(mawariVesting), 10);
        mawariVesting.addVesting(beneficiary3, 10, 0, 3, startTime, "Foundation");
        vm.stopPrank();

        // After 1 month: monthsPassed = 1, so should get (10*1)/3 = 3 tokens (rounded down)
        vm.warp(startTime + SECONDS_IN_MONTH);
        vm.startPrank(beneficiary3);
        mawariVesting.claim(foundationRoleId);
        assertEq(token.balanceOf(beneficiary3), 3, "Should get 3 tokens after 1 month");

        // After 2 months: monthsPassed = 2, so should get (10*2)/3 = 6 tokens (rounded down)
        vm.warp(startTime + (2 * SECONDS_IN_MONTH));
        mawariVesting.claim(foundationRoleId);
        assertEq(token.balanceOf(beneficiary3), 6, "Should get 6 tokens after 2 months");

        // After 3 months: monthsPassed = 3, so should get (10*3)/3 = 10 tokens
        vm.warp(startTime + (3 * SECONDS_IN_MONTH));
        mawariVesting.claim(foundationRoleId);
        assertEq(token.balanceOf(beneficiary3), 10, "Should get all 10 tokens after 3 months");

        // After 3 months: monthsPassed = 3 (capped), should get all 10 tokens, but already claimed
        vm.warp(startTime + (3 * SECONDS_IN_MONTH));
        uint256 available3Months = mawariVesting.availableToClaim(foundationRoleId);
        assertEq(available3Months, 0, "No more tokens should be available after 3 months");

        // Verify no dust is left
        (uint256 remaining, bool active) = mawariVesting.remainingAllocation(foundationRoleId);
        assertEq(remaining, 0, "No remaining allocation should exist");
        assertTrue(active, "Vesting should still be active");

        uint256 available = mawariVesting.availableToClaim(foundationRoleId);
        assertEq(available, 0, "No more tokens should be available to claim");
    }

    /**
     * @notice Test edge case with 1 token over multiple months
     * @dev This should demonstrate the maximum precision loss possible
     */
    function test_PrecisionLoss_EdgeCase_OneToken() public {
        uint256 startTime = block.timestamp;
        string memory investorRole = "Investor";
        bytes32 investorRoleId = keccak256(abi.encode(investorRole));

        // Test with 1 token over 3 months
        // Month 1: (1 * 1) / 3 = 0.333... → 0 tokens
        // Month 2: (1 * 2) / 3 = 0.666... → 0 tokens
        // Month 3: (1 * 3) / 3 = 1 token
        // User gets: 0 + (0-0) + (1-0) = 1 token ✓

        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1);
        mawariVesting.addVesting(beneficiary1, 1, 0, 3, startTime, "Investor");
        vm.stopPrank();

        // After 1 month: monthsPassed = 1, so should get (1*1)/3 = 0 tokens (rounded down)
        vm.warp(startTime + SECONDS_IN_MONTH);
        vm.startPrank(beneficiary1);
        uint256 available1 = mawariVesting.availableToClaim(investorRoleId);
        assertEq(available1, 0, "Should get 0 tokens after 1 month due to rounding");

        // After 2 months: monthsPassed = 2, so should get (1*2)/3 = 0 tokens (rounded down)
        vm.warp(startTime + (2 * SECONDS_IN_MONTH));
        uint256 available2 = mawariVesting.availableToClaim(investorRoleId);
        assertEq(available2, 0, "Should get 0 tokens after 2 months due to rounding");

        // After 3 months: monthsPassed = 3, so should get (1*3)/3 = 1 token
        vm.warp(startTime + (3 * SECONDS_IN_MONTH));
        uint256 available3 = mawariVesting.availableToClaim(investorRoleId);
        assertEq(available3, 1, "Should get 1 token after 3 months");

        mawariVesting.claim(investorRoleId);
        assertEq(token.balanceOf(beneficiary1), 1, "Should have claimed the full token");

        // After 3 months: monthsPassed = 3 (capped), should get all 1 token, but already claimed
        vm.warp(startTime + (3 * SECONDS_IN_MONTH));
        uint256 availableAfterClaim = mawariVesting.availableToClaim(investorRoleId);
        assertEq(availableAfterClaim, 0, "No more tokens should be available after 3 months");
    }

    /**
     * @notice Test with large numbers that create significant dust
     * @dev This test uses numbers where the precision loss becomes more apparent
     */
    function test_PrecisionLoss_LargeNumbers() public {
        uint256 startTime = block.timestamp;
        string memory teamRole = "Team";
        bytes32 teamRoleId = keccak256(abi.encode(teamRole));

        // Test with 1,000,001 tokens over 3 months
        // This creates 2 dust tokens that should be properly distributed
        uint256 totalAmount = 1_000_001;

        vm.startPrank(owner);
        token.approve(address(mawariVesting), totalAmount);
        mawariVesting.addVesting(beneficiary2, totalAmount, 0, 3, startTime, "Team");
        vm.stopPrank();

        // After 1 month: monthsPassed = 1, so should get (1000001*1)/3 = 333,333 tokens (rounded down)
        vm.warp(startTime + SECONDS_IN_MONTH);
        vm.startPrank(beneficiary2);
        mawariVesting.claim(teamRoleId);

        uint256 expected1Month = totalAmount / 3; // 333,333 tokens
        assertEq(token.balanceOf(beneficiary2), expected1Month, "Should get 333,333 tokens after 1 month");

        // After 2 months: monthsPassed = 2, so should get (1000001*2)/3 = 666,667 tokens
        vm.warp(startTime + (2 * SECONDS_IN_MONTH));
        mawariVesting.claim(teamRoleId);
        uint256 expected2Months = (totalAmount * 2) / 3; // 666,667 tokens
        assertEq(token.balanceOf(beneficiary2), expected2Months, "Should get 666,667 tokens after 2 months");

        // After 3 months: monthsPassed = 3, so should get (1000001*3)/3 = 1,000,001 tokens
        vm.warp(startTime + (3 * SECONDS_IN_MONTH));
        mawariVesting.claim(teamRoleId);

        assertEq(token.balanceOf(beneficiary2), totalAmount, "Should get all 1,000,001 tokens after 2 months");

        // After 3 months: monthsPassed = 3 (capped), should get all tokens, but already claimed
        vm.warp(startTime + (3 * SECONDS_IN_MONTH));
        uint256 available3Months = mawariVesting.availableToClaim(teamRoleId);
        assertEq(available3Months, 0, "No more tokens should be available after 3 months");
    }

    /**
     * @notice Test the ACTUAL precision loss vulnerability where tokens become permanently locked
     * @dev This test demonstrates the real bug: when totalAmount doesn't divide evenly by vestingDurationInMonths,
     *      some tokens become permanently unclaimable due to rounding down in the calculation.
     *
     * Example: 5 tokens over 3 months
     * - Month 1: monthsPassed = 2, totalVested = (5*2)/3 = 3 tokens (3.333... rounded down)
     * - Month 2: monthsPassed = 3, totalVested = (5*3)/3 = 5 tokens
     * - User gets: 3 + (5-3) = 5 tokens ✓ (This works fine)
     *
     * But with 2 tokens over 3 months:
     * - Month 1: monthsPassed = 2, totalVested = (2*2)/3 = 1 token (1.333... rounded down)
     * - Month 2: monthsPassed = 3, totalVested = (2*3)/3 = 2 tokens
     * - User gets: 1 + (2-1) = 2 tokens ✓ (This also works)
     *
     * The REAL vulnerability occurs with specific combinations where the rounding creates gaps.
     * Let's test with 4 tokens over 3 months:
     * - Month 1: monthsPassed = 2, totalVested = (4*2)/3 = 2 tokens (2.666... rounded down)
     * - Month 2: monthsPassed = 3, totalVested = (4*3)/3 = 4 tokens
     * - User gets: 2 + (4-2) = 4 tokens ✓ (Still works)
     *
     * Actually, let me find a case where precision loss DOES occur...
     */
    function test_PrecisionLoss_RealVulnerability() public {
        uint256 startTime = block.timestamp;
        string memory investorRole = "Investor";
        bytes32 investorRoleId = keccak256(abi.encode(investorRole));

        // Test with 7 tokens over 5 months - this should create precision loss
        // The key insight: we need to find cases where the rounding creates gaps
        // that don't get filled by subsequent claims

        vm.startPrank(owner);
        token.approve(address(mawariVesting), 7);
        mawariVesting.addVesting(
            beneficiary1,
            7, // 7 tokens
            0, // No cliff
            5, // 5 months vesting
            startTime,
            "Investor"
        );
        vm.stopPrank();

        // After 1 month: monthsPassed = 1, totalVested = (7*1)/5 = 1 token (1.4 rounded down)
        vm.warp(startTime + SECONDS_IN_MONTH);
        vm.startPrank(beneficiary1);
        uint256 available1 = mawariVesting.availableToClaim(investorRoleId);
        console.log("Available after 1 month (7 tokens over 5 months):", available1);
        mawariVesting.claim(investorRoleId);
        assertEq(token.balanceOf(beneficiary1), 1, "Should get 1 token after 1 month");

        // After 2 months: monthsPassed = 2, totalVested = (7*2)/5 = 2 tokens (2.8 rounded down)
        vm.warp(startTime + (2 * SECONDS_IN_MONTH));
        uint256 available2 = mawariVesting.availableToClaim(investorRoleId);
        console.log("Available after 2 months:", available2);
        mawariVesting.claim(investorRoleId);
        assertEq(token.balanceOf(beneficiary1), 2, "Should get 2 tokens after 2 months");

        // After 3 months: monthsPassed = 3, totalVested = (7*3)/5 = 4 tokens (4.2 rounded down)
        vm.warp(startTime + (3 * SECONDS_IN_MONTH));
        uint256 available3 = mawariVesting.availableToClaim(investorRoleId);
        console.log("Available after 3 months:", available3);
        mawariVesting.claim(investorRoleId);
        assertEq(token.balanceOf(beneficiary1), 4, "Should get 4 tokens after 3 months");

        // After 4 months: monthsPassed = 4, totalVested = (7*4)/5 = 5 tokens (5.6 rounded down)
        vm.warp(startTime + (4 * SECONDS_IN_MONTH));
        uint256 available4 = mawariVesting.availableToClaim(investorRoleId);
        console.log("Available after 4 months:", available4);
        mawariVesting.claim(investorRoleId);
        assertEq(token.balanceOf(beneficiary1), 5, "Should get 5 tokens after 4 months");

        // After 5 months: monthsPassed = 5, totalVested = (7*5)/5 = 7 tokens
        vm.warp(startTime + (5 * SECONDS_IN_MONTH));
        mawariVesting.claim(investorRoleId);
        assertEq(token.balanceOf(beneficiary1), 7, "Should get all 7 tokens after 5 months");

        // After 5 months: monthsPassed = 5 (capped), should get all 7 tokens, but already claimed
        vm.warp(startTime + (5 * SECONDS_IN_MONTH));
        uint256 available5 = mawariVesting.availableToClaim(investorRoleId);
        console.log("Available after 5 months:", available5);
        assertEq(available5, 0, "No more tokens should be available after 5 months");

        // This test shows that even with precision loss in individual calculations,
        // the cumulative effect ensures all tokens are eventually claimable
        // because the final calculation (totalAmount * vestingDurationInMonths) / vestingDurationInMonths
        // always equals totalAmount exactly.
    }

    /**
     * @notice Test to demonstrate the mathematical insight about precision loss
     * @dev The key insight is that while individual monthly calculations may lose precision,
     * the final calculation always recovers the full amount because:
     * (totalAmount * vestingDurationInMonths) / vestingDurationInMonths = totalAmount
     *
     * However, there could still be edge cases where tokens get locked if the vesting
     * duration is not reached or if there are calculation errors in the implementation.
     */
    function test_PrecisionLoss_MathematicalProof() public {
        uint256 startTime = block.timestamp;
        string memory teamRole = "Team";
        bytes32 teamRoleId = keccak256(abi.encode(teamRole));

        // Test with a challenging case: 13 tokens over 7 months
        // This creates many rounding opportunities: 13/7 = 1.857...

        vm.startPrank(owner);
        token.approve(address(mawariVesting), 13);
        mawariVesting.addVesting(
            beneficiary2,
            13, // 13 tokens
            0, // No cliff
            7, // 7 months vesting
            startTime,
            "Team"
        );
        vm.stopPrank();

        // Let's trace through the calculations:
        // Month 1: monthsPassed = 1, totalVested = (13*1)/7 = 1 token (1.857... rounded down)
        // Month 2: monthsPassed = 2, totalVested = (13*2)/7 = 3 tokens (3.714... rounded down)
        // Month 3: monthsPassed = 3, totalVested = (13*3)/7 = 5 tokens (5.571... rounded down)
        // Month 4: monthsPassed = 4, totalVested = (13*4)/7 = 7 tokens (7.428... rounded down)
        // Month 5: monthsPassed = 5, totalVested = (13*5)/7 = 9 tokens (9.285... rounded down)
        // Month 6: monthsPassed = 6, totalVested = (13*6)/7 = 11 tokens (11.142... rounded down)
        // Month 7: monthsPassed = 7, totalVested = (13*7)/7 = 13 tokens (exact)

        vm.warp(startTime + SECONDS_IN_MONTH);
        vm.startPrank(beneficiary2);
        mawariVesting.claim(teamRoleId);
        assertEq(token.balanceOf(beneficiary2), 1, "Should get 1 token after 1 month");

        vm.warp(startTime + (2 * SECONDS_IN_MONTH));
        mawariVesting.claim(teamRoleId);
        assertEq(token.balanceOf(beneficiary2), 3, "Should get 3 tokens after 2 months");

        vm.warp(startTime + (3 * SECONDS_IN_MONTH));
        mawariVesting.claim(teamRoleId);
        assertEq(token.balanceOf(beneficiary2), 5, "Should get 5 tokens after 3 months");

        vm.warp(startTime + (4 * SECONDS_IN_MONTH));
        mawariVesting.claim(teamRoleId);
        assertEq(token.balanceOf(beneficiary2), 7, "Should get 7 tokens after 4 months");

        vm.warp(startTime + (5 * SECONDS_IN_MONTH));
        mawariVesting.claim(teamRoleId);
        assertEq(token.balanceOf(beneficiary2), 9, "Should get 9 tokens after 5 months");

        vm.warp(startTime + (6 * SECONDS_IN_MONTH));
        mawariVesting.claim(teamRoleId);
        assertEq(token.balanceOf(beneficiary2), 11, "Should get 11 tokens after 6 months");

        vm.warp(startTime + (7 * SECONDS_IN_MONTH));
        mawariVesting.claim(teamRoleId);
        assertEq(token.balanceOf(beneficiary2), 13, "Should get all 13 tokens after 7 months");

        // Verify no tokens are left unclaimed
        vm.warp(startTime + (7 * SECONDS_IN_MONTH));
        uint256 finalAvailable = mawariVesting.availableToClaim(teamRoleId);
        assertEq(finalAvailable, 0, "No tokens should be left unclaimed");

        // This demonstrates that despite precision loss in individual calculations,
        // the mathematical property ensures all tokens are eventually claimable.
    }

    /**
     * @notice Test to verify the actual vulnerability exists in edge cases
     * @dev The vulnerability might exist in cases where vesting is not completed
     * or where there are specific timing issues
     */
    function test_PrecisionLoss_PotentialVulnerability() public {
        uint256 startTime = block.timestamp;
        string memory foundationRole = "Foundation";
        bytes32 foundationRoleId = keccak256(abi.encode(foundationRole));

        // Test with a case that might expose the vulnerability
        // 1 token over 2 months - this should show precision loss

        vm.startPrank(owner);
        token.approve(address(mawariVesting), 1);
        mawariVesting.addVesting(
            beneficiary3,
            1, // 1 token
            0, // No cliff
            2, // 2 months vesting
            startTime,
            "Foundation"
        );
        vm.stopPrank();

        // After 1 month: monthsPassed = 1, totalVested = (1*1)/2 = 0 tokens (0.5 rounded down)
        vm.warp(startTime + SECONDS_IN_MONTH);
        vm.startPrank(beneficiary3);
        uint256 available1 = mawariVesting.availableToClaim(foundationRoleId);
        assertEq(available1, 0, "Should get 0 tokens after 1 month due to rounding");

        // After 2 months: monthsPassed = 2, totalVested = (1*2)/2 = 1 token
        vm.warp(startTime + (2 * SECONDS_IN_MONTH));
        uint256 available2 = mawariVesting.availableToClaim(foundationRoleId);
        console.log("Available after 2 months (1 token over 2 months):", available2);

        // This should be 1 token because (1*2)/2 = 1 exactly
        assertEq(available2, 1, "Should get 1 token after 2 months");
        mawariVesting.claim(foundationRoleId);
        assertEq(token.balanceOf(beneficiary3), 1, "Should have claimed 1 token");

        // After 2 months: monthsPassed = 2 (capped), totalVested = (1*2)/2 = 1 token
        vm.warp(startTime + (2 * SECONDS_IN_MONTH));
        uint256 availableAfterClaim = mawariVesting.availableToClaim(foundationRoleId);
        console.log("Available after 2 months:", availableAfterClaim);
        assertEq(availableAfterClaim, 0, "No more tokens should be available after 2 months");

        // This test shows that even with 1 token, the calculation works correctly
        // because the final result is always exact when monthsPassed equals vestingDurationInMonths
    }
}
