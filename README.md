# LPScore

A comprehensive liquidity provider reputation and performance tracking system built on the Stacks blockchain. LPScore measures LP pool stability, impermanent loss management, and long-term position performance with oracle-based metrics.

## Overview

LPScore provides a transparent, on-chain reputation system for liquidity providers. It tracks provider performance across multiple metrics including position stability, impermanent loss management, and duration commitment. The system uses a weighted scoring algorithm and performance oracles to deliver accurate, verifiable reputation scores.

## Features

- **Pool Management**: Register and manage liquidity pools with token pair tracking
- **Position Tracking**: Monitor individual LP positions with entry/exit tracking
- **Multi-Metric Scoring System**:
  - Stability Score (40% weight): Measures position consistency and low volatility exposure
  - Impermanent Loss Management Score (30% weight): Evaluates IL mitigation effectiveness
  - Duration Score (30% weight): Rewards long-term liquidity provision
- **Performance Oracles**: Submit and track price ratios, volume, and volatility indices
- **Pool Metrics**: Aggregate analytics including average volatility, total volume, and participant counts
- **Provider Analytics**: Track total positions, active positions, and cumulative liquidity provided
- **Reputation Scores**: 0-100 scoring system with weighted performance metrics

## Technical Specifications

### Blockchain Platform
- **Network**: Stacks
- **Language**: Clarity
- **Clarity Version**: 3
- **Epoch**: Latest

### Smart Contract Details
- **Contract Name**: LPScore
- **Version**: 1.0.0
- **Contract Path**: `LPScore_contract/contracts/LPScore.clar`

### Scoring Algorithm

The overall score is calculated using weighted components:

```
Overall Score = (Stability Score × 40%) + (IL Management Score × 30%) + (Duration Score × 30%)
```

**Thresholds and Constants:**
- Minimum duration for bonus: 4,320 blocks (~30 days)
- Stability threshold: 80%
- Maximum score: 100
- Price ratio precision: 1,000,000x multiplier

### Data Structures

**Pools**
- Pool ID, name, token pair (A/B)
- Creator, active status
- Total liquidity, creation timestamp

**Positions**
- Position ID, pool ID, provider address
- Liquidity amount, entry price ratio
- Entry/exit blocks, active status

**LP Scores**
- Stability, IL management, and duration scores
- Overall score, total/active position counts
- Total liquidity provided, last update timestamp

**Oracle Data**
- Price ratios, volume, volatility index
- Reporter address, block height

**Pool Metrics**
- Average volatility and IL rate
- Total volume, participant count

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js (for package management)
- Stacks wallet for deployment

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd LPScore
```

2. Navigate to the contract directory:
```bash
cd LPScore_contract
```

3. Install dependencies:
```bash
npm install
```

4. Run Clarinet checks:
```bash
clarinet check
```

5. Run tests (if available):
```bash
clarinet test
```

## Usage Examples

### Register a Pool

```clarity
(contract-call? .LPScore register-pool
    "STX-USDA"
    'SP000000000000000000002Q6VF78.token-a
    'SP000000000000000000002Q6VF78.token-b)
```

### Open a Position

```clarity
(contract-call? .LPScore open-position
    u0                    ;; pool-id
    u1000000              ;; liquidity amount
    u1000000)             ;; entry price ratio (1:1)
```

### Submit Oracle Data

```clarity
(contract-call? .LPScore submit-oracle-data
    u0                    ;; pool-id
    u1050000              ;; price ratio (1.05:1)
    u50000000             ;; volume
    u25)                  ;; volatility index (0-100)
```

### Close a Position

```clarity
(contract-call? .LPScore close-position
    u0                    ;; position-id
    u980000)              ;; exit price ratio (0.98:1)
```

### Query LP Score

```clarity
(contract-call? .LPScore get-lp-score
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7
    u0)                   ;; pool-id
```

### Get Pool Information

```clarity
(contract-call? .LPScore get-pool u0)
```

### Get Position Details

```clarity
(contract-call? .LPScore get-position u0)
```

### Calculate Impermanent Loss

```clarity
(contract-call? .LPScore calculate-impermanent-loss
    u1000000              ;; entry ratio
    u1200000)             ;; exit ratio
```

## Contract Functions Documentation

### Public Functions

#### `register-pool`
Registers a new liquidity pool. Only callable by contract owner.

**Parameters:**
- `pool-name` (string-ascii 50): Pool identifier name
- `token-a` (principal): First token contract
- `token-b` (principal): Second token contract

**Returns:** `(response uint uint)` - Pool ID on success

#### `open-position`
Opens a new liquidity provider position in a pool.

**Parameters:**
- `pool-id` (uint): Target pool identifier
- `liquidity-amount` (uint): Amount of liquidity to provide
- `entry-price-ratio` (uint): Current price ratio × 1,000,000

**Returns:** `(response uint uint)` - Position ID on success

#### `close-position`
Closes an active liquidity position and calculates performance scores.

**Parameters:**
- `position-id` (uint): Position to close
- `exit-price-ratio` (uint): Current price ratio × 1,000,000

**Returns:** `(response bool uint)` - Success status

#### `submit-oracle-data`
Submits oracle data for a pool (requires oracle enabled).

**Parameters:**
- `pool-id` (uint): Target pool
- `price-ratio` (uint): Current price ratio × 1,000,000
- `volume` (uint): Trading volume
- `volatility-index` (uint): Volatility measure (0-100)

**Returns:** `(response bool uint)` - Success status

#### `update-lp-score`
Manually updates an LP score based on current metrics.

**Parameters:**
- `provider` (principal): LP address
- `pool-id` (uint): Pool identifier

**Returns:** `(response uint uint)` - New overall score

#### `toggle-pool-status`
Activates or deactivates a pool. Admin only.

**Parameters:**
- `pool-id` (uint): Pool to toggle

**Returns:** `(response bool uint)` - Success status

#### `set-oracle-enabled`
Enables or disables oracle submissions. Admin only.

**Parameters:**
- `enabled` (bool): Oracle status

**Returns:** `(response bool uint)` - Success status

### Read-Only Functions

#### `get-pool`
Retrieves pool information.

**Parameters:**
- `pool-id` (uint): Pool identifier

**Returns:** Pool details or none

#### `get-position`
Retrieves position information.

**Parameters:**
- `position-id` (uint): Position identifier

**Returns:** Position details or none

#### `get-lp-score`
Retrieves LP score for a provider in a specific pool.

**Parameters:**
- `provider` (principal): LP address
- `pool-id` (uint): Pool identifier

**Returns:** Score details or none

#### `get-oracle-data`
Retrieves oracle data for a pool at a specific block.

**Parameters:**
- `pool-id` (uint): Pool identifier
- `block-height-param` (uint): Block height

**Returns:** Oracle data or none

#### `get-pool-metrics`
Retrieves aggregated pool metrics.

**Parameters:**
- `pool-id` (uint): Pool identifier

**Returns:** Pool metrics or none

#### `get-provider-positions`
Retrieves all position IDs for a provider.

**Parameters:**
- `provider` (principal): LP address

**Returns:** List of position IDs or none

#### `calculate-impermanent-loss`
Calculates impermanent loss between two price ratios.

**Parameters:**
- `entry-ratio` (uint): Entry price ratio × 1,000,000
- `exit-ratio` (uint): Exit price ratio × 1,000,000

**Returns:** IL rate value

#### `has-position-in-pool`
Checks if a provider has positions in a pool.

**Parameters:**
- `provider` (principal): LP address
- `pool-id` (uint): Pool identifier

**Returns:** `true` or `false`

## Deployment Guide

### Development Network (Devnet)

1. Start Clarinet console:
```bash
clarinet console
```

2. Deploy contract:
```clarity
(contract-call? .LPScore register-pool "TEST-POOL" .token-a .token-b)
```

### Testnet Deployment

1. Configure settings in `settings/Testnet.toml`

2. Deploy using Clarinet:
```bash
clarinet deployments apply -p testnet
```

3. Verify deployment:
```bash
clarinet deployments status -p testnet
```

### Mainnet Deployment

1. Review and update `settings/Mainnet.toml`

2. Ensure contract is thoroughly tested

3. Deploy to mainnet:
```bash
clarinet deployments apply -p mainnet
```

4. Verify contract on [Stacks Explorer](https://explorer.stacks.co)

## Security Notes

### Access Control
- Contract owner has exclusive rights to register pools and toggle settings
- Only position owners can close their positions
- Oracle submissions require oracle to be enabled

### Error Handling
The contract implements comprehensive error codes:
- `ERR-NOT-AUTHORIZED (u100)`: Unauthorized access attempt
- `ERR-INVALID-POOL (u101)`: Pool does not exist
- `ERR-POSITION-NOT-FOUND (u102)`: Position does not exist
- `ERR-INVALID-AMOUNT (u103)`: Invalid liquidity amount
- `ERR-ORACLE-NOT-FOUND (u104)`: Oracle data not available
- `ERR-ALREADY-EXISTS (u105)`: Duplicate entry
- `ERR-INVALID-SCORE (u106)`: Score out of valid range
- `ERR-POOL-NOT-ACTIVE (u107)`: Pool is inactive

### Best Practices

1. **Position Management**: Always verify pool status before opening positions
2. **Price Ratios**: Use consistent precision (multiply by 1,000,000) for all ratios
3. **Oracle Data**: Ensure oracle data is submitted regularly for accurate scoring
4. **Score Updates**: Scores are automatically calculated on position close, but can be manually updated
5. **Pool Activity**: Monitor pool status as inactive pools cannot accept new positions
6. **Liquidity Amounts**: Validate amounts before opening positions to avoid reverts

### Limitations

- Maximum 100 positions per provider (list size constraint)
- Price ratio precision limited to 6 decimal places
- Volatility index range: 0-100
- Scores are averaged when positions close, not recalculated from scratch

### Audit Recommendations

Before mainnet deployment:
- Conduct third-party security audit
- Perform extensive testing on testnet
- Verify oracle integration mechanisms
- Test edge cases for IL calculations
- Review access control patterns
- Validate arithmetic operations for overflow/underflow

## License

This project is provided as-is for educational and commercial use.

## Contributing

Contributions are welcome. Please submit pull requests or open issues for bugs and feature requests.

## Support

For questions or support, please open an issue in the repository.
