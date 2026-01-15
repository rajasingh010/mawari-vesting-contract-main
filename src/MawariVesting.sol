// SPDX-License-Identifier: MIT
pragma solidity 0.8.27;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts-upgradeable/access/Ownable2StepUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";

/**
 * @title MawariVestingSchedule
 * @author Mawari Networks
 * @notice A comprehensive vesting contract that manages token distribution with role-based access control
 * @dev Implements time-locked token vesting with cliff periods, role-based claiming, and administrative controls
 */
contract MawariVestingSchedule is
    Initializable,
    PausableUpgradeable,
    Ownable2StepUpgradeable,
    ReentrancyGuardUpgradeable,
    UUPSUpgradeable
{
    using SafeERC20 for IERC20;

    /// @notice Number of seconds in a month (30 days)
    uint256 public constant SECONDS_IN_MONTH = 30 days;

    /// @notice Maximum duration in months (10 years)
    uint256 public constant MAX_MONTHS = 120;

    /// @notice Maximum length of role name in characters
    uint256 public constant MAX_ROLE_LENGTH = 25;

    /// @notice The ERC20 token being vested
    IERC20 public token;

    /// @notice Vesting schedule structure for each role
    /// @param totalAmount Total amount of tokens allocated for vesting
    /// @param claimedAmount Amount of tokens already claimed
    /// @param startTime Timestamp when vesting begins
    /// @param cliffDurationInMonths Number of months before vesting starts
    /// @param vestingDurationInMonths Total duration of vesting period in months
    /// @param lastClaimedTime Timestamp of the last claim
    /// @param role Role name provided during setup (e.g., "Investor", "Community").
    /// @param initialized Whether this vesting schedule has been set up
    /// @param active Whether this vesting schedule is active
    /// @param totalPausedTime Cumulative duration in seconds that this vesting schedule has been paused
    /// @param pausedAt Timestamp when the vesting schedule was last paused (0 if not currently paused)
    struct VestingSchedule {
        uint256 totalAmount;
        uint256 claimedAmount;
        uint256 startTime;
        uint256 lastClaimedTime;
        string role;
        uint8 cliffDurationInMonths;
        uint8 vestingDurationInMonths;
        bool initialized;
        bool active;
        uint256 totalPausedTime;
        uint256 pausedAt;
    }

    /// @notice Whether role-based claiming is enabled
    bool public roleBasedVestingClaimEnabled;

    /// @notice Total amount of tokens allocated to all active vesting schedules
    uint256 public totalAllocated;

    /// @notice Mapping from role id to assigned beneficiary address
    mapping(bytes32 roleId => address beneficiary) public roleToAddress;

    /// @notice Mapping from role name to its derived role id
    mapping(string role => bytes32 roleId) private roleToRoleId;

    /// @notice Mapping from role id to its vesting schedule
    mapping(bytes32 roleId => VestingSchedule schedule) private vestings;

    event VestingAdded(
        bytes32 indexed roleId,
        string role,
        address indexed beneficiary,
        uint256 amount,
        uint256 cliffMonths,
        uint256 vestingMonths,
        uint256 startTime
    );
    event Claimed(bytes32 indexed roleId, address indexed beneficiary, uint256 amount, uint256 remainingAllocation);
    event RoleBasedVestingClaimEnabled(bool enabled);
    event Deposited(uint256 amount);
    event Withdrawn(address to, uint256 amount);
    event BeneficiaryUpdated(bytes32 indexed roleId, address oldBeneficiary, address newBeneficiary);
    event VestingStateChanged(bytes32 indexed roleId, bool active);

    error VestingAlreadyInitialized();
    error NotWhitelisted();
    error NothingToClaim();
    error InvalidStartTime();
    error InvalidAmount();
    error InvalidVestingMonths();
    error InvalidRoleId();
    error InvalidBeneficiary();
    error RoleBasedVestingClaimNotEnabled();
    error RoleBasedVestingClaimAlreadySet();
    error RoleAlreadyAssigned();
    error VestingNotInitialized();
    error InvalidCliffMonths();
    error InvalidAddress();
    error InvalidToken();
    error SameBeneficiary();
    error InvalidRoleName();
    error RoleNameTooLong();
    error InvalidOwner();
    error VestingStateAlreadySet();
    error VestingNotActive();
    error InsufficientAllowance();
    error InsufficientFreeBalance();
    error InvalidDuration();
    error ParametersLeadToOverflow();

    /// @notice Modifier to ensure only the assigned role can call the function
    /// @param roleId The role id to check
    modifier onlyRole(bytes32 roleId) {
        if (roleToAddress[roleId] != msg.sender) revert NotWhitelisted();
        _;
    }

    /// @notice Constructor for upgradeable contract (disabled)
    /// @dev This constructor is disabled to prevent direct instantiation
    constructor() {
        _disableInitializers();
    }

    /// @notice Initializer to initialize the vesting contract
    /// @param _token The ERC20 token to be vested
    /// @param _owner The owner address
    /// @param _roleBasedVestingClaimEnabled Whether role-based claiming should be enabled
    function initialize(IERC20 _token, address _owner, bool _roleBasedVestingClaimEnabled) public initializer {
        if (_token == IERC20(address(0))) revert InvalidToken();
        if (_owner == address(0)) revert InvalidOwner();

        __Pausable_init();
        __Ownable2Step_init();
        __ReentrancyGuard_init();
        __UUPSUpgradeable_init();

        _transferOwnership(_owner);
        token = _token;
        roleBasedVestingClaimEnabled = _roleBasedVestingClaimEnabled;
    }

    /// @notice Allows role holders to claim their vested tokens
    /// @param _roleId The role id (bytes32) to claim tokens for
    /// @dev Requires role-based claiming to be enabled and caller to be assigned to the specified role id
    function claim(bytes32 _roleId) external nonReentrant whenNotPaused onlyRole(_roleId) {
        if (!roleBasedVestingClaimEnabled) revert RoleBasedVestingClaimNotEnabled();
        if (!vestings[_roleId].initialized) revert VestingNotInitialized();
        if (!vestings[_roleId].active) revert VestingNotActive();
        _releaseVesting(_roleId);
    }

    /// @notice Allows owner to deposit tokens into the contract
    /// @param amount Amount of tokens to deposit
    function deposit(uint256 amount) external onlyOwner {
        if (amount == 0) revert InvalidAmount();
        token.safeTransferFrom(msg.sender, address(this), amount);
        emit Deposited(amount);
    }

    /// @notice Allows owner to withdraw tokens from the contract
    /// @param to Address to receive the withdrawn tokens
    /// @param amount Amount of tokens to withdraw
    /// @dev Ensures withdrawal doesn't reduce balance below totalAllocated to protect vesting commitments
    function withdraw(address to, uint256 amount) external onlyOwner {
        if (to == address(0)) revert InvalidAddress();
        if (amount == 0) revert InvalidAmount();

        uint256 freeBalance = getFreeBalance();

        if (amount > freeBalance) {
            revert InsufficientFreeBalance();
        }

        token.safeTransfer(to, amount);
        emit Withdrawn(to, amount);
    }

    /// @notice Allows owner to add a new vesting schedule
    /// @param beneficiary Address of the beneficiary
    /// @param amount Total amount of tokens to vest
    /// @param cliffMonths Number of months before vesting starts
    /// @param vestingMonths Total duration of vesting in months
    /// @param startTime Timestamp when vesting begins
    /// @param role Role name for the beneficiary (e.g., "Investor", "Community").
    /// @dev The role id is derived as keccak256(abi.encode(role)) and stored internally.
    /// @dev Transfers the vesting amount from the owner to the contract before creating the schedule.
    function addVesting(
        address beneficiary,
        uint256 amount,
        uint8 cliffMonths,
        uint8 vestingMonths,
        uint256 startTime,
        string memory role
    ) external onlyOwner whenNotPaused {
        if (bytes(role).length == 0) revert InvalidRoleName();
        if (bytes(role).length > MAX_ROLE_LENGTH) revert RoleNameTooLong();

        bytes32 roleId = keccak256(abi.encode(role));
        if (roleId == bytes32(0) || roleId == bytes32(type(uint256).max)) revert InvalidRoleId();

        if (vestings[roleId].initialized) revert VestingAlreadyInitialized();
        if (roleToAddress[roleId] != address(0)) revert RoleAlreadyAssigned();
        if (beneficiary == address(0)) revert InvalidBeneficiary();
        if (amount == 0) revert InvalidAmount();
        if (startTime < block.timestamp) revert InvalidStartTime();
        if (vestingMonths == 0 || vestingMonths > MAX_MONTHS) revert InvalidVestingMonths();
        if (cliffMonths > MAX_MONTHS) revert InvalidCliffMonths();
        if (uint256(cliffMonths) + uint256(vestingMonths) > MAX_MONTHS) revert InvalidDuration();

        if (amount > type(uint256).max / MAX_MONTHS) {
            revert ParametersLeadToOverflow();
        }

        if (token.allowance(msg.sender, address(this)) < amount) {
            revert InsufficientAllowance();
        }

        token.safeTransferFrom(msg.sender, address(this), amount);

        vestings[roleId] = VestingSchedule({
            totalAmount: amount,
            claimedAmount: 0,
            startTime: startTime,
            lastClaimedTime: startTime,
            cliffDurationInMonths: cliffMonths,
            vestingDurationInMonths: vestingMonths,
            initialized: true,
            active: true,
            role: role,
            totalPausedTime: 0,
            pausedAt: 0
        });

        unchecked {
            totalAllocated += amount;
        }

        roleToAddress[roleId] = beneficiary;
        roleToRoleId[role] = roleId;

        emit VestingAdded(roleId, role, beneficiary, amount, cliffMonths, vestingMonths, startTime);
    }

    /// @notice Allows owner to release vested tokens for a specific role
    /// @param roleId The role id (bytes32) to release tokens for
    function releaseVestingToRole(bytes32 roleId) external nonReentrant onlyOwner whenNotPaused {
        address beneficiary = roleToAddress[roleId];
        if (beneficiary == address(0)) revert InvalidBeneficiary();
        if (!vestings[roleId].initialized) revert VestingNotInitialized();
        if (!vestings[roleId].active) revert VestingNotActive();
        _releaseVesting(roleId);
    }

    /// @notice Allows owner to pause the contract
    function pause() external onlyOwner {
        _pause();
    }

    /// @notice Allows owner to unpause the contract
    function unpause() external onlyOwner {
        _unpause();
    }

    /// @notice Allows owner to enable/disable role-based claiming
    /// @param enabled Whether to enable role-based claiming
    function setRoleBasedVestingClaimEnabled(bool enabled) external onlyOwner whenNotPaused {
        if (enabled == roleBasedVestingClaimEnabled) revert RoleBasedVestingClaimAlreadySet();
        roleBasedVestingClaimEnabled = enabled;
        emit RoleBasedVestingClaimEnabled(enabled);
    }

    /// @notice Allows owner to update the beneficiary address for a specific role
    /// @param roleId The role id (bytes32) to update the beneficiary for
    /// @param newBeneficiary The new beneficiary address
    /// @dev This function is intended for cases where the old beneficiary wallet is compromised, lost, or otherwise inaccessible.
    function updateBeneficiaryAddress(bytes32 roleId, address newBeneficiary) external onlyOwner whenNotPaused {
        if (newBeneficiary == address(0)) revert InvalidBeneficiary();
        if (roleToAddress[roleId] == address(0)) revert InvalidRoleId();

        address oldBeneficiary = roleToAddress[roleId];
        if (oldBeneficiary == newBeneficiary) revert SameBeneficiary();

        roleToAddress[roleId] = newBeneficiary;
        emit BeneficiaryUpdated(roleId, oldBeneficiary, newBeneficiary);
    }

    /// @notice Allows owner to pause/resume vesting for a specific role
    /// @param roleId The role id to modify
    /// @param active Whether to activate (true) or deactivate (false) vesting
    /// @dev When pausing, records the pause timestamp. When reactivating, accumulates the paused duration.
    /// @dev Only counts paused time that occurs after the cliff period, as paused time before cliff doesn't affect vesting.
    function setVestingState(bytes32 roleId, bool active) external onlyOwner {
        if (!vestings[roleId].initialized) revert VestingNotInitialized();
        if (vestings[roleId].active == active) revert VestingStateAlreadySet();

        VestingSchedule storage schedule = vestings[roleId];

        if (active) {
            // Reactivating: accumulate paused time if it was paused
            // Only count paused time that occurs after the cliff period
            if (schedule.pausedAt > 0) {
                uint256 cliffEndTime = schedule.startTime + (schedule.cliffDurationInMonths * SECONDS_IN_MONTH);
                // Only accumulate paused time from max(pausedAt, cliffEndTime) to now
                uint256 pauseStart = schedule.pausedAt > cliffEndTime ? schedule.pausedAt : cliffEndTime;
                if (block.timestamp > pauseStart) {
                    unchecked {
                        schedule.totalPausedTime += block.timestamp - pauseStart;
                    }
                }
                schedule.pausedAt = 0;
            }
        } else {
            // Pausing: record the pause timestamp
            schedule.pausedAt = block.timestamp;
        }

        schedule.active = active;
        emit VestingStateChanged(roleId, active);
    }

    /// @notice Calculates the amount of tokens available to claim for a role
    /// @param _roleId The role id (bytes32) to check available tokens for
    /// @return vestedAmount Amount of tokens available to claim for the specified role id
    /// @dev Subtracts total paused time from elapsed time to prevent retroactive vesting during paused periods
    function availableToClaim(bytes32 _roleId) public view returns (uint256 vestedAmount) {
        VestingSchedule storage schedule = vestings[_roleId];
        if (
            !schedule.active || !schedule.initialized
                || block.timestamp < schedule.startTime + (schedule.cliffDurationInMonths * SECONDS_IN_MONTH)
        ) {
            return 0;
        }
        unchecked {
            // Calculate cliff end time
            uint256 cliffEndTime = schedule.startTime + (schedule.cliffDurationInMonths * SECONDS_IN_MONTH);

            // Calculate total paused time
            // Note: When schedule.active == true, pausedAt is always 0 (reset on reactivation),
            // so we only need to use totalPausedTime which contains all accumulated paused time
            uint256 currentPausedTime = schedule.totalPausedTime;

            // Calculate elapsed time after cliff, subtracting paused time
            uint256 timeAfterCliff = block.timestamp - cliffEndTime;

            // Subtract paused time to prevent retroactive vesting
            // Only subtract paused time that occurred after the cliff
            if (timeAfterCliff > currentPausedTime) {
                timeAfterCliff -= currentPausedTime;
            } else {
                timeAfterCliff = 0;
            }

            uint256 monthsPassed = (timeAfterCliff / SECONDS_IN_MONTH);

            if (monthsPassed > schedule.vestingDurationInMonths) {
                monthsPassed = schedule.vestingDurationInMonths; // Cap at full vesting
            }

            // Total vested so far
            uint256 totalVested = (schedule.totalAmount * (monthsPassed)) / schedule.vestingDurationInMonths;

            // Remove what is already claimed
            if (totalVested > schedule.claimedAmount) {
                vestedAmount = totalVested - schedule.claimedAmount;
            } else {
                vestedAmount = 0;
            }
            return vestedAmount;
        }
    }

    /// @notice Returns the vesting schedule for a given role
    /// @param _roleId The role id (bytes32) to get vesting schedule for
    /// @return The vesting schedule structure for the specified role id
    function getVesting(bytes32 _roleId) external view returns (VestingSchedule memory) {
        return vestings[_roleId];
    }

    /// @notice Returns the remaining allocation for a given role
    /// @param _roleId The role id (bytes32) to check remaining allocation for
    /// @return remaining Remaining tokens left to be claimed for the specified role id
    /// @return active Whether the vesting schedule is currently active
    function remainingAllocation(bytes32 _roleId) external view returns (uint256 remaining, bool active) {
        VestingSchedule storage schedule = vestings[_roleId];
        if (!schedule.initialized) revert VestingNotInitialized();

        active = schedule.active;
        if (!active) {
            return (remaining, active);
        }

        unchecked {
            remaining = schedule.totalAmount - schedule.claimedAmount;
        }
    }

    /// @notice Returns the role id for a given role
    /// @param role The role name to get the role id for
    /// @return The role id (bytes32) for the specified role name
    function getRoleId(string memory role) external view returns (bytes32) {
        return roleToRoleId[role];
    }

    /// @notice Returns the free (unallocated) balance available for withdrawal
    /// @return The amount of tokens that can be withdrawn without affecting vesting commitments
    function getFreeBalance() public view returns (uint256) {
        uint256 contractBalance = token.balanceOf(address(this));
        if (contractBalance > totalAllocated) {
            return contractBalance - totalAllocated;
        }
        return 0;
    }

    /// @notice Internal function to release vested tokens to a role holder
    /// @param _roleId The role id (bytes32) to release tokens for
    function _releaseVesting(bytes32 _roleId) internal {
        uint256 amount = availableToClaim(_roleId);
        uint256 remainingAmount;

        if (amount == 0) revert NothingToClaim();

        unchecked {
            totalAllocated -= amount;
            vestings[_roleId].claimedAmount += amount;
            vestings[_roleId].lastClaimedTime = block.timestamp;

            remainingAmount = vestings[_roleId].totalAmount - vestings[_roleId].claimedAmount;
        }
        token.safeTransfer(roleToAddress[_roleId], amount);

        emit Claimed(_roleId, roleToAddress[_roleId], amount, remainingAmount);
    }

    /// @notice Authorizes the upgrade (UUPS pattern)
    /// @param newImplementation Address of the new implementation
    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}
}
