# Mawari Vesting Contract

A comprehensive token vesting smart contract system built with Foundry for the Mawari Network ecosystem.

## Overview

The Mawari Vesting Contract provides a flexible and secure token vesting mechanism with role-based access control. It supports multiple vesting schedules with different cliff periods, vesting durations, and string-based role assignments.

## Features

- **UUPS Upgradeable**: Contract supports upgrades via Universal Upgradeable Proxy Standard
- **String-Based Roles**: Flexible role system using string names (e.g., "Investor", "Community", "Foundation")
- **Flexible Vesting Schedules**: Configurable cliff periods and vesting durations
- **Dual Claiming Modes**: Role-based claiming and owner-controlled releases
- **Role-Specific Control**: Pause/resume vesting for individual roles without affecting others
- **Owner Controls**: Pause/unpause functionality, token deposits/withdrawals, and beneficiary management
- **Beneficiary Updates**: Owner can update beneficiary addresses for existing vesting schedules
- **Security**: Reentrancy protection, input validation, access controls, and SafeERC20
- **Comprehensive Testing**: Full test coverage for all functionality including edge cases

## Contract Architecture

### Core Components

- **MawariVestingSchedule**: Main vesting contract (UUPS upgradeable)
- **ERC1967Proxy**: Proxy contract for upgradeable functionality
- **String-Based Roles**: Flexible role system using any meaningful string names
- **VestingSchedule Struct**: Contains all vesting parameters for each role, including paused time tracking (`totalPausedTime`, `pausedAt`)

### Initialization Parameters

The contract uses an `initialize()` function instead of a constructor (UUPS pattern):

- `_token`: Address of the ERC20 token to be vested
- `_owner`: Address that will own the contract and have administrative privileges
- `_roleBasedVestingClaimEnabled`: Boolean flag to enable/disable role-based claiming

### Key Functions

- `initialize()`: Initialize the upgradeable contract with token, owner, and settings
- `addVesting()`: Create new vesting schedules with string role assignment
- `claim(bytes32)`: Claim vested tokens (role-based claiming using role ID)
- `releaseVestingToRole(bytes32)`: Owner can release tokens for specific roles
- `availableToClaim(bytes32)`: Check claimable amount for any role
- `getRoleId(string)`: Get role ID from role name
- `getVesting(bytes32)`: Get the complete vesting schedule for a role
- `remainingAllocation(bytes32)`: Get remaining unclaimed tokens and active status for a role
- `getFreeBalance()`: Get the free (unallocated) balance available for withdrawal
- `setVestingState(bytes32, bool)`: Owner can pause/resume vesting for specific roles
- `updateBeneficiaryAddress(bytes32, address)`: Owner can update beneficiary for existing roles
- `deposit(uint256)`: Owner deposits tokens into the contract
- `withdraw(address, uint256)`: Owner withdraws tokens from the contract
- `pause()`: Owner can pause the entire contract
- `unpause()`: Owner can unpause the entire contract
- `setRoleBasedVestingClaimEnabled(bool)`: Toggle role-based claiming mode
- `_authorizeUpgrade(address)`: Owner-only function to authorize contract upgrades

## Common Roles Usage

The contract supports flexible string-based roles. Common examples include:

| Role         | Typical Allocation | Vesting Duration | Cliff Duration |
| ------------ | ------------------ | ---------------- | -------------- |
| Investor     | 27%                | 24 months        | 18 months      |
| Team         | 15%                | 24 months        | 18 months      |
| Foundation   | 14%                | 6 months         | 0 months       |
| Community    | 4%                 | 6 months         | 0 months       |
| SPV          | Variable           | Variable         | Variable       |
| QosNode      | Variable           | Variable         | Variable       |
| GuardianNode | Variable           | Variable         | Variable       |
| PulseNode    | Variable           | Variable         | Variable       |
| StreamNode   | Variable           | Variable         | Variable       |

**Note**: Roles are now strings (e.g., `"Investor"`, `"Team"`, `"Community"`), providing maximum flexibility for different ecosystems.

## Development

### Prerequisites

- [Foundry](https://book.getfoundry.sh/getting-started/installation)
- Node.js (for additional tooling)

### Setup

```bash
# Clone the repository
git clone <repository-url>
cd mawari-vesting-contract

# Install dependencies
forge install

# Build contracts
forge build
```

### Testing

```bash
# Run all tests
forge test

# Run specific test file
forge test --match-path test/AddVestingTests.t.sol

# Run with verbose output
forge test -vvv

# Run gas snapshots
forge snapshot
```

### Test Structure

- **AddVestingTests.t.sol**: Tests for vesting schedule creation and validation
- **Claim.t.sol**: Tests for token claiming functionality and full scenarios
- **AdminSettings.t.sol**: Tests for administrative functions, settings, and beneficiary updates
- **ReleaseByOwner.t.sol**: Tests for owner-controlled token releases
- **VestingActiveCases.t.sol**: Tests for role-specific vesting state control (active/inactive)
- **AuditFixes.t.sol**: Comprehensive tests for audit fixes including paused vesting time tracking, overflow protection, and withdrawal safeguards
- **AdditionalCoverage.t.sol**: Additional edge cases and coverage tests
- **AccessControlBug.t.sol**: Tests for access control and role-based claiming
- **InsufficientBalanceTest.t.sol**: Tests for insufficient balance scenarios
- **PrecisionLossTest.t.sol**: Tests for precision loss in vesting calculations
- **UpgradeCases.t.sol**: Tests for contract upgrade scenarios (UUPS pattern)

### Code Quality

```bash
# Format code
forge fmt

# Lint (if configured)
forge lint
```

## Deployment

The contract uses the UUPS (Universal Upgradeable Proxy Standard) pattern and can be deployed using the provided deployment script that requires environment variables for configuration.

### UUPS Architecture

The contract is deployed as:

1. **Implementation Contract**: Contains the actual contract logic
2. **Proxy Contract**: Points to the implementation and stores state
3. **Initialization**: Proxy is initialized with contract parameters

This allows for future upgrades while maintaining the same contract address and preserving all state.

### Environment Variables

Before deployment, set the following environment variables:

- `PRIVATE_KEY`: Private key of the deployer account (hex format, e.g., `0xabc...`)
- `TOKEN_ADDRESS`: Address of the ERC20 token to be vested
- `OWNER`: Address that will own the vesting contract
- `ROLE_BASED_ENABLED`: Whether to enable role-based claiming (true/false)

### Local Development

```bash
# Set environment variables
export PRIVATE_KEY=0xabc...
export TOKEN_ADDRESS=0x...
export OWNER=0x...
export ROLE_BASED_ENABLED=true

# Start local node
anvil

# Deploy to local network
forge script script/DeployVesting.s.sol:DeployVesting --rpc-url http://localhost:8545 --broadcast
```

### Mainnet/Testnet

```bash
# Set environment variables
export PRIVATE_KEY=0xabc...
export TOKEN_ADDRESS=0x...
export OWNER=0x...
export ROLE_BASED_ENABLED=true

# Deploy to specific network
forge script script/DeployVesting.s.sol:DeployVesting --rpc-url <rpc-url> --broadcast -vv
```

### Deployment Example

```bash
# Example for a test token deployment
export PRIVATE_KEY=0x1234567890abcdef...
export TOKEN_ADDRESS=0x1234567890abcdef1234567890abcdef12345678
export OWNER=0x1234567890abcdef1234567890abcdef12345678
export ROLE_BASED_ENABLED=true

forge script script/DeployVesting.s.sol:DeployVesting --rpc-url https://sepolia.ethereum.org/ --broadcast -vv
```

### Deployment Output

The deployment script will output:

- **Implementation Contract Address**: The actual contract logic
- **Proxy Contract Address**: The upgradeable contract interface
- **Token Address**: The ERC20 token being vested
- **Role-based Claiming Status**: Whether role-based claiming is enabled

**Note**: Use the proxy contract address for all interactions, as it maintains state and supports upgrades.

## Usage Examples

### Creating Vesting Schedules

```solidity
// Approve tokens first (required)
token.approve(address(mawariVesting), 270000000 * 10**18);

// Add vesting for investor
mawariVesting.addVesting(
    investorAddress,
    270000000 * 10**18, // 270M tokens
    18, // 18 months cliff
    24, // 24 months vesting
    block.timestamp, // Start time (must be >= current block timestamp)
    "Investor" // String role name
);
```

### Claiming Tokens

```solidity
// Get role ID from role name
bytes32 investorRoleId = mawariVesting.getRoleId("Investor");

// Claim as role holder
mawariVesting.claim(investorRoleId);

// Check available amount
uint256 available = mawariVesting.availableToClaim(investorRoleId);
```

### Owner Functions

```solidity
// Deposit tokens into contract
mawariVesting.deposit(1000000 * 10**18);

// Pause contract
mawariVesting.pause();

// Release tokens for specific role
mawariVesting.releaseVestingToRole(mawariVesting.getRoleId("Team"));

// Pause vesting for specific role (role-specific control)
mawariVesting.setVestingState(mawariVesting.getRoleId("Investor"), false);

// Resume vesting for specific role
mawariVesting.setVestingState(mawariVesting.getRoleId("Investor"), true);

// Update beneficiary address for existing role
mawariVesting.updateBeneficiaryAddress(roleId, newBeneficiaryAddress);

// Withdraw tokens from contract
mawariVesting.withdraw(ownerAddress, 500000 * 10**18);

// Toggle role-based claiming
mawariVesting.setRoleBasedVestingClaimEnabled(true);
```

## Security Considerations

- **UUPS Upgrade Control**: Only contract owner can authorize upgrades via `_authorizeUpgrade()`
- **Access Control**: Only contract owner can create vesting schedules and manage tokens
- **Role Validation**: String roles are validated and converted to secure role IDs
- **Hash Collision Prevention**: Uses `abi.encode()` instead of `abi.encodePacked()` to prevent hash collisions
- **Reentrancy Protection**: All external calls are protected with ReentrancyGuard
- **Input Validation**: All parameters are validated before processing
- **Pausable**: Contract can be paused in emergency situations
- **Role-Specific Control**: Individual roles can be paused/resumed without affecting others
- **Paused Time Tracking**: Paused periods are tracked and excluded from vesting calculations, preventing retroactive vesting
- **SafeERC20**: Secure token transfers with proper error handling
- **Role-Based Access**: Each role can only be assigned to one address and claimed by that address
- **Role Uniqueness**: Each role can only have one vesting schedule
- **Beneficiary Validation**: Owner cannot update to the same beneficiary address
- **Initialization Protection**: Contract uses `_disableInitializers()` to prevent direct instantiation

## Error Handling

The contract defines custom errors for better gas efficiency:

- `InvalidRoleId`: Role ID is invalid or role doesn't exist
- `InvalidAmount`: Zero or invalid token amounts
- `InvalidStartTime`: Start time must be greater than or equal to current block timestamp (cannot be in the past)
- `InvalidVestingMonths`: Zero vesting duration or exceeds MAX_MONTHS
- `InvalidCliffMonths`: Cliff duration exceeds MAX_MONTHS
- `RoleAlreadyAssigned`: Role already has an assigned address
- `VestingAlreadyInitialized`: Role already has a vesting schedule
- `NotWhitelisted`: Caller doesn't have required role
- `NothingToClaim`: No tokens available to claim
- `VestingNotActive`: Vesting is paused for the specified role
- `RoleBasedVestingClaimNotEnabled`: Role-based claiming is disabled
- `RoleBasedVestingClaimAlreadySet`: Setting same value for role-based claiming
- `VestingNotInitialized`: Vesting schedule not found for role
- `VestingStateAlreadySet`: Attempting to set the same vesting state
- `InvalidBeneficiary`: Zero address provided as beneficiary
- `InvalidAddress`: Zero address provided for withdrawal
- `SameBeneficiary`: Attempting to set the same beneficiary address
- `InvalidToken`: Zero address provided for token contract
- `InvalidOwner`: Zero address provided for contract owner
- `InvalidRoleName`: Empty role name provided
- `RoleNameTooLong`: Role name exceeds maximum length (25 characters)
- `InsufficientAllowance`: Token allowance is insufficient for `addVesting()` operation
- `InsufficientFreeBalance`: Withdrawal amount exceeds available free balance (balance minus total allocated)
- `InvalidDuration`: Combined cliff and vesting duration exceeds MAX_MONTHS (120 months)
- `ParametersLeadToOverflow`: Vesting amount would cause overflow in vesting calculations

## Role-Specific Vesting Control

The contract supports role-specific vesting control, allowing administrators to pause or resume vesting for individual roles without affecting others. This feature provides granular control over token distribution with proper time tracking to prevent retroactive vesting.

### Key Features

- **Individual Role Control**: Pause/resume vesting for specific roles independently
- **Paused Time Tracking**: Paused periods are tracked and excluded from vesting calculations
- **No Retroactive Vesting**: Paused time does not count toward vesting progress, preventing tokens from vesting retroactively when reactivated
- **Reversible**: Administrators can reactivate paused roles at any time
- **Isolation**: Changes to one role don't affect other roles
- **Transparency**: State changes are logged via events
- **Cumulative Tracking**: Multiple pause/reactivate cycles are properly tracked

### Usage Scenarios

**Compliance Issues**: Pause vesting for a specific role due to regulatory concerns

```solidity
// Pause investor vesting due to compliance issues
mawariVesting.setVestingState(mawariVesting.getRoleId("Investor"), false);
```

**Security Incidents**: Temporarily halt vesting for compromised roles

```solidity
// Pause team vesting due to security incident
mawariVesting.setVestingState(mawariVesting.getRoleId("Team"), false);

// Resume after security review
mawariVesting.setVestingState(mawariVesting.getRoleId("Team"), true);
```

**Business Restructuring**: Adjust vesting for specific roles during organizational changes

```solidity
// Pause multiple roles during restructuring
mawariVesting.setVestingState(mawariVesting.getRoleId("Foundation"), false);
mawariVesting.setVestingState(mawariVesting.getRoleId("Community"), false);
```

### State Behavior

When a role is **active** (default):

- Tokens vest according to the schedule
- Beneficiaries can claim vested tokens
- Owner can release tokens for the role
- Vesting time accumulates normally

When a role is **inactive** (paused):

- No new tokens vest (vesting stops immediately)
- Paused time is tracked and recorded
- Already-vested tokens remain claimable (if claimed before pause)
- Beneficiaries cannot claim (returns `VestingNotActive` error)
- Owner cannot release tokens (returns `VestingNotActive` error)
- `availableToClaim()` returns 0
- `remainingAllocation()` returns 0

### Paused Time Tracking

The contract tracks paused periods to ensure paused time does not contribute to vesting progress:

- **When Pausing**: The current timestamp is recorded in `pausedAt`
- **When Reactivating**: Only paused time that occurs **after the cliff period** is added to `totalPausedTime` and `pausedAt` is reset to 0
- **Vesting Calculation**: `totalPausedTime` (which contains all accumulated paused time) is subtracted from elapsed time when calculating vested amounts
- **Pre-Cliff Pausing**: Paused time before the cliff period does not affect vesting, as vesting hasn't started yet
- **Note**: When a schedule is active (`active == true`), `pausedAt` is always 0, so only `totalPausedTime` is used in calculations

This ensures that if a vesting schedule is paused for 6 months and then reactivated, those 6 months do not count toward vesting progress. Only active vesting time contributes to token vesting.

**Important**: Only paused time that occurs **after the cliff period ends** is tracked and subtracted from vesting calculations. Paused time before the cliff is ignored because vesting hasn't begun.

**Example Scenario 1: Pausing After Cliff**

- 12-month vesting schedule with 6-month cliff starts at T=0
- Cliff ends at T=6 months
- Paused at T=9 months (3 months vested after cliff)
- Reactivated at T=15 months (6 months paused after cliff)
- At T=18 months: Only 6 months are vested (3 months before pause + 3 months after reactivation)
- The 6 months of paused time are excluded from vesting calculations

**Example Scenario 2: Pausing Before Cliff**

- 12-month vesting schedule with 6-month cliff starts at T=0
- Paused at T=1 month (before cliff ends)
- Reactivated at T=7 months (1 month after cliff ends)
- At T=7 months: 0 months vested (the 1 month after cliff was paused, so it doesn't count)
- At T=8 months: 1 month vested (1 month of active time after reactivation)
- The paused time before cliff (T=1 to T=6) is ignored, but paused time after cliff (T=6 to T=7) is excluded

### Events

State changes emit `VestingStateChanged` events:

```solidity
event VestingStateChanged(bytes32 roleId, bool active);
```

## Beneficiary Address Updates

The `updateBeneficiaryAddress()` function allows the owner to update the beneficiary address for existing vesting schedules. This is intended for cases where the old beneficiary wallet is compromised, lost, or otherwise inaccessible.

## Vesting Calculation Logic

The contract uses a monthly vesting calculation that accounts for paused periods. The formula ensures that paused time does not contribute to vesting progress:

```solidity
// Calculate cliff end time
uint256 cliffEndTime = startTime + (cliffDurationInMonths * SECONDS_IN_MONTH);

// Calculate total paused time
// Note: When schedule.active == true, pausedAt is always 0 (reset on reactivation),
// so we only need to use totalPausedTime which contains all accumulated paused time
uint256 currentPausedTime = totalPausedTime;

// Time after cliff period
uint256 timeAfterCliff = block.timestamp - cliffEndTime;

// Subtract paused time to prevent retroactive vesting
// Only subtract paused time that occurred after the cliff
if (timeAfterCliff > currentPausedTime) {
    timeAfterCliff -= currentPausedTime;
} else {
    timeAfterCliff = 0;
}

// Calculate months passed (effective vesting time)
uint256 monthsPassed = (timeAfterCliff / SECONDS_IN_MONTH);

// Cap at full vesting duration
if (monthsPassed > vestingDurationInMonths) {
    monthsPassed = vestingDurationInMonths;
}

// Calculate vested amount
uint256 totalVested = (totalAmount * monthsPassed) / vestingDurationInMonths;
uint256 availableToClaim = totalVested - claimedAmount;
```

**Important Notes:**

- The first month's tokens become available 30 days after the cliff period ends
- Cliff period prevents any vesting until the specified duration passes
- **Paused time is excluded**: Time spent in paused state does not count toward vesting progress
- **Pre-cliff pausing**: Paused time before the cliff period is ignored (vesting hasn't started yet)
- **Post-cliff pausing**: Only paused time after the cliff period is tracked and excluded from calculations
- **Cumulative tracking**: Multiple pause/reactivate cycles are properly accumulated
- Maximum total duration (cliff + vesting) is 120 months (10 years)
- Vesting is calculated in 30-day months (defined by `SECONDS_IN_MONTH`)
- Roles use secure role IDs derived from string names via `keccak256(abi.encode())`
- All precision loss in vesting calculations is automatically handled at vesting completion

**Paused Time Example:**

- Schedule: 12-month vesting with 6-month cliff, starts at T=0
- Cliff ends at T=6 months
- T=9 months: 3 months vested after cliff (25% of tokens)
- T=9 months: Paused (pausedAt recorded)
- T=15 months: Reactivated (6 months of paused time after cliff added to totalPausedTime)
- T=18 months: Only 6 months vested (50% of tokens), not 12 months
- The 6 months of paused time after cliff are excluded from calculations

## Gas Optimization

- Custom errors instead of strings for better gas efficiency
- Packed structs for storage efficiency
- Unchecked arithmetic where safe (in vesting calculations)
- Minimal external calls and efficient loops
- Immutable variables for constants
- SafeERC20 for gas-efficient token transfers

## Foundry Commands

### Build

```bash
forge build
```

### Test

```bash
forge test
```

### Format

```bash
forge fmt
```

### Gas Snapshots

```bash
forge snapshot
```

### Anvil (Local Node)

```bash
anvil
```

### Cast (Contract Interaction)

```bash
cast <subcommand>
```

### Help

```bash
forge --help
anvil --help
cast --help
```

## Upgrading the Contract

The contract supports upgrades via the UUPS pattern. To upgrade:

1. **Deploy New Implementation**: Deploy a new version of the contract
2. **Authorize Upgrade**: Call `upgradeToAndCall()` on the proxy contract
3. **Verify Upgrade**: Ensure the new implementation works correctly

### Upgrade Example

```solidity
// Deploy new implementation
MawariVestingScheduleV2 newImplementation = new MawariVestingScheduleV2();

// Upgrade proxy to new implementation
proxy.upgradeToAndCall(address(newImplementation), "");

// Verify upgrade
assertEq(proxy.implementation(), address(newImplementation));
```

### Important Upgrade Considerations

- **Storage Layout**: New implementations must maintain the same storage layout
- **Initialization**: New implementations should not reinitialize existing state
- **Testing**: Thoroughly test upgrades on testnets before mainnet deployment
- **Timing**: Coordinate upgrades with stakeholders to minimize disruption

## Documentation

- [Foundry Book](https://book.getfoundry.sh/)
- [OpenZeppelin Contracts](https://docs.openzeppelin.com/contracts/)
- [UUPS Pattern](https://docs.openzeppelin.com/contracts/4.x/api/proxy#UUPSUpgradeable)

## License

MIT License - see LICENSE file for details.
