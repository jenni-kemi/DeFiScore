# DeFiScore

A DeFi-specific reputation smart contract for the Stacks blockchain that tracks protocol interaction history, liquidation events, and borrower default patterns with dynamic risk scoring.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage](#usage)
- [Contract Functions](#contract-functions)
- [Deployment](#deployment)
- [Security Notes](#security-notes)
- [License](#license)

## Overview

DeFiScore is a Clarity smart contract designed to provide on-chain reputation scoring for DeFi participants on the Stacks blockchain. The contract enables authorized DeFi protocols to report user activities including loan repayments, liquidations, defaults, and general interactions. Based on these events, the contract calculates and maintains a dynamic reputation score (0-1000) for each registered user.

This reputation system allows lending protocols, DEXs, and other DeFi applications to make informed decisions about user trustworthiness, enabling features like:

- Risk-based interest rates
- Collateral requirements based on reputation
- Access to premium DeFi features for high-reputation users
- Cross-protocol reputation portability

## Features

### Dynamic Risk Scoring
- Score range: 0-1000 with 500 as the initial score
- Automatic score adjustments based on DeFi activities
- Longevity bonus rewards for long-term participants

### Risk Tier Classification
| Tier | Score Range | Description |
|------|-------------|-------------|
| Excellent | 850-1000 | Highest trust level |
| Good | 700-849 | Above average reliability |
| Fair | 500-699 | Average risk profile |
| Poor | 300-499 | Below average, higher risk |
| High-Risk | 0-299 | Significant default history |

### Event Tracking
- **Successful Repayments**: +10 points per event
- **Liquidations**: -50 points per event
- **Defaults**: -100 points per event
- **Protocol Interactions**: +2 points per event
- **Longevity Bonus**: +5 points per 1000 blocks of account age

### Protocol Authorization System
- Only authorized protocols can report user events
- Protocol registration and management by contract owner
- Protocol activity tracking and statistics

### Comprehensive User Profiles
- Total interaction count
- Borrowing and repayment history
- Liquidation and default tracking
- Per-protocol statistics
- Score change history

## Technical Specifications

| Property | Value |
|----------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Version | 1.0.0 |
| Score Range | 0-1000 |
| Initial Score | 500 |

### Data Structures

**User Profile**
```clarity
{
  score: uint,                    ;; Current reputation score (0-1000)
  total-interactions: uint,       ;; Total protocol interactions
  successful-repayments: uint,    ;; Number of successful loan repayments
  liquidations: uint,             ;; Number of liquidation events
  defaults: uint,                 ;; Number of defaults
  total-borrowed: uint,           ;; Total amount ever borrowed
  total-repaid: uint,             ;; Total amount repaid
  registration-block: uint,       ;; Block when user registered
  last-activity-block: uint,      ;; Block of last activity
  is-active: bool                 ;; Whether account is active
}
```

**Protocol Profile**
```clarity
{
  name: (string-ascii 64),
  protocol-type: (string-ascii 32),  ;; lending, dex, yield, etc.
  total-reports: uint,
  registration-block: uint,
  is-active: bool
}
```

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller is not the contract owner |
| u101 | ERR-USER-NOT-FOUND | User profile does not exist |
| u102 | ERR-PROTOCOL-NOT-FOUND | Protocol is not registered |
| u103 | ERR-ALREADY-REGISTERED | User or protocol already registered |
| u104 | ERR-INVALID-SCORE | Score value out of valid range |
| u105 | ERR-INVALID-AMOUNT | Amount must be greater than zero |
| u106 | ERR-PROTOCOL-NOT-AUTHORIZED | Protocol is not authorized to report |
| u107 | ERR-SELF-ACTION | Cannot perform action on self |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v1.0.0 or higher
- [Node.js](https://nodejs.org/) v16 or higher (for testing)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/DeFiScore.git
cd DeFiScore
```

2. Install dependencies:
```bash
cd DeFiScore_contract
npm install
```

3. Verify the installation:
```bash
clarinet check
```

## Usage

### User Registration

Users must register before their reputation can be tracked:

```clarity
(contract-call? .DeFiScore register-user)
```

### Protocol Registration (Owner Only)

Register a DeFi protocol to authorize it for reporting events:

```clarity
(contract-call? .DeFiScore register-protocol
  'SP1234...PROTOCOL_ADDRESS
  "Lending Protocol Name"
  "lending")
```

### Reporting Events (Authorized Protocols Only)

**Record a successful repayment:**
```clarity
(contract-call? .DeFiScore record-repayment 'SP1234...USER_ADDRESS u1000000)
```

**Record a liquidation:**
```clarity
(contract-call? .DeFiScore record-liquidation 'SP1234...USER_ADDRESS u500000)
```

**Record a default:**
```clarity
(contract-call? .DeFiScore record-default 'SP1234...USER_ADDRESS u2000000)
```

**Record a borrow:**
```clarity
(contract-call? .DeFiScore record-borrow 'SP1234...USER_ADDRESS u1500000)
```

**Record a general interaction:**
```clarity
(contract-call? .DeFiScore record-interaction 'SP1234...USER_ADDRESS)
```

### Querying User Data

**Get full user profile:**
```clarity
(contract-call? .DeFiScore get-user-profile 'SP1234...USER_ADDRESS)
```

**Get user score:**
```clarity
(contract-call? .DeFiScore get-user-score 'SP1234...USER_ADDRESS)
```

**Get risk tier:**
```clarity
(contract-call? .DeFiScore get-user-risk-tier 'SP1234...USER_ADDRESS)
```

**Get comprehensive risk assessment:**
```clarity
(contract-call? .DeFiScore get-risk-assessment 'SP1234...USER_ADDRESS)
```

## Contract Functions

### Public Functions

| Function | Parameters | Description | Access |
|----------|------------|-------------|--------|
| `register-user` | None | Register caller as a new user | Anyone |
| `register-protocol` | `protocol`, `name`, `protocol-type` | Register an authorized protocol | Owner |
| `record-repayment` | `user`, `amount` | Record successful loan repayment | Authorized Protocol |
| `record-liquidation` | `user`, `amount` | Record liquidation event | Authorized Protocol |
| `record-default` | `user`, `amount` | Record default event | Authorized Protocol |
| `record-borrow` | `user`, `amount` | Record borrow event | Authorized Protocol |
| `record-interaction` | `user` | Record general protocol interaction | Authorized Protocol |
| `deactivate-protocol` | `protocol` | Deactivate a registered protocol | Owner |
| `reactivate-protocol` | `protocol` | Reactivate a deactivated protocol | Owner |
| `transfer-ownership` | `new-owner` | Transfer contract ownership | Owner |

### Read-Only Functions

| Function | Parameters | Description |
|----------|------------|-------------|
| `get-user-profile` | `user` | Get complete user profile |
| `get-user-score` | `user` | Get user's current score |
| `get-user-risk-tier` | `user` | Get user's risk tier classification |
| `get-adjusted-score` | `user` | Get score with longevity bonus applied |
| `get-protocol-info` | `protocol` | Get protocol registration info |
| `is-protocol-authorized` | `protocol` | Check if protocol is authorized |
| `get-user-protocol-stats` | `user`, `protocol` | Get user stats for specific protocol |
| `get-score-history` | `user` | Get user's latest score change |
| `get-total-users` | None | Get total registered users count |
| `get-total-protocols` | None | Get total registered protocols count |
| `get-contract-owner` | None | Get current contract owner |
| `get-repayment-ratio` | `user` | Calculate user's repayment percentage |
| `get-risk-assessment` | `user` | Get comprehensive risk assessment |

## Deployment

### Local Development (Clarinet Console)

```bash
cd DeFiScore_contract
clarinet console
```

### Testnet Deployment

1. Configure your deployment settings in `settings/Testnet.toml`

2. Deploy the contract:
```bash
clarinet deployments apply -p deployments/testnet-plan.yaml
```

### Mainnet Deployment

1. Configure your deployment settings in `settings/Mainnet.toml`

2. Ensure you have sufficient STX for deployment fees

3. Deploy the contract:
```bash
clarinet deployments apply -p deployments/mainnet-plan.yaml
```

### Running Tests

```bash
cd DeFiScore_contract
npm test
```

Or using Clarinet directly:
```bash
clarinet test
```

## Security Notes

### Access Control
- The contract implements a two-tier authorization system: contract owner and authorized protocols
- Only the contract owner can register/deactivate protocols and transfer ownership
- Only authorized and active protocols can report user events
- Users can only register themselves (no third-party registration)

### Score Bounds Protection
- All score adjustments are bounded between 0 and 1000
- The `adjust-score` function prevents integer overflow and underflow

### Protocol Trust Model
- Authorized protocols are trusted to report accurate information
- Protocol registration should be carefully vetted before authorization
- Deactivated protocols cannot report new events but historical data remains

### Recommendations
1. **Audit the contract** before mainnet deployment
2. **Implement a timelock** for ownership transfers in production
3. **Monitor protocol activity** for suspicious reporting patterns
4. **Consider multi-sig ownership** for enhanced security
5. **Regularly review** authorized protocols and deactivate unused ones

### Known Limitations
- Score history only tracks the most recent change per user
- No built-in dispute resolution mechanism for incorrect reports
- Protocol reports are final and cannot be reverted by users
- No native slashing mechanism for malicious protocol reporters

## License

This project is licensed under the MIT License. See the LICENSE file for details.

---

Built on the [Stacks](https://www.stacks.co/) blockchain using [Clarity](https://docs.stacks.co/clarity/overview).
