# Justicor - Automated Justice Execution Contract

Justicor is a Clarity smart contract designed for automated execution of justice decisions on the Stacks blockchain. It serves as the enforcement arm of dispute resolution systems, converting judicial decisions into concrete blockchain actions.

## Overview

Justicor operates as a subsidiary contract that works in conjunction with dispute resolution platforms (like Arbiter contracts) to automatically execute justice decisions. When a dispute is resolved, Justicor ensures that the outcomes are properly enforced through various execution mechanisms.

## Core Features

### Execution Management
- **Automated Justice Execution**: Converts dispute resolutions into executable blockchain actions
- **Multiple Execution Types**: Supports payment transfers, reputation updates, and asset freezing
- **Status Tracking**: Monitors execution progress from pending to completion or failure
- **Retry Logic**: Built-in mechanisms to handle failed executions

### Payment System
- **Direct STX Transfers**: Facilitates compensation payments between dispute parties
- **Balance Verification**: Checks account balances before attempting transfers
- **Fallback Enforcement**: Initiates asset freezing when direct payments fail

### Reputation Management
- **Score Tracking**: Maintains reputation scores for platform participants
- **Penalty System**: Applies reputation penalties for dispute violations
- **Historical Records**: Tracks penalty history and rehabilitation timelines

### Asset Enforcement
- **Asset Freezing**: Temporarily locks assets for enforcement purposes
- **Freeze Management**: Administrative controls for asset release
- **Compliance Tracking**: Monitors compliance with enforcement actions

### Executor Network
- **Authorized Executors**: Registered parties who can execute justice decisions
- **Performance Tracking**: Monitors executor success rates and reliability
- **Stake Requirements**: Minimum stake amounts to ensure executor commitment
- **Authorization Management**: Administrative approval process for new executors

### Escrow Services
- **Secure Holdings**: Temporary custody of funds during dispute processes
- **Conditional Release**: Automated release based on dispute outcomes
- **Multi-party Access**: Controlled access for dispute participants and administrators

## Contract Architecture

### Data Structures

**Executions Map**
```clarity
{ execution-id: uint } -> {
  dispute-id: uint,
  execution-type: uint,
  winner: principal,
  loser: principal,
  amount: uint,
  created-at: uint,
  status: uint,
  executor: (optional principal)
}
```

**Executor Registry**
```clarity
{ executor: principal } -> {
  authorized: bool,
  total-executions: uint,
  successful-executions: uint,
  stake-amount: uint
}
```

**Escrow Accounts**
```clarity
{ account-id: uint } -> {
  dispute-id: uint,
  holder: principal,
  amount: uint,
  released: bool,
  released-to: (optional principal)
}
```

### Execution Types

1. **Payment Execution (Type 0)**: Direct STX transfers between parties
2. **Reputation Update (Type 1)**: Modifications to user reputation scores
3. **Asset Freeze (Type 2)**: Temporary asset lockup for enforcement

### Status Codes

- `EXECUTION_PENDING (0)`: Awaiting execution
- `EXECUTION_COMPLETED (1)`: Successfully executed
- `EXECUTION_FAILED (2)`: Execution failed
- `EXECUTION_CANCELLED (3)`: Administratively cancelled

## Public Functions

### Core Execution Functions

**create-execution**
```clarity
(create-execution dispute-id execution-type winner loser amount)
```
Creates a new execution order for a resolved dispute. Only callable by authorized Arbiter contracts or contract owner.

**execute-justice**
```clarity
(execute-justice execution-id)
```
Executes a pending justice decision. Only callable by authorized executors.

### Executor Management

**register-executor**
```clarity
(register-executor stake-amount)
```
Registers a new executor with the required stake amount.

**authorize-executor**
```clarity
(authorize-executor executor)
```
Authorizes a registered executor to perform executions. Admin-only function.

### Escrow Management

**create-escrow-account**
```clarity
(create-escrow-account dispute-id amount)
```
Creates an escrow account for holding funds during disputes.

**release-escrow**
```clarity
(release-escrow account-id recipient)
```
Releases escrowed funds to the specified recipient.

### Integration Functions

**notify-dispute-resolved**
```clarity
(notify-dispute-resolved dispute-id winner loser compensation-amount)
```
Notification endpoint for Arbiter contracts to trigger automatic execution creation.

### Administrative Functions

**update-min-stake**
```clarity
(update-min-stake new-stake)
```
Updates the minimum stake requirement for executors.

**emergency-cancel-execution**
```clarity
(emergency-cancel-execution execution-id)
```
Emergency cancellation of pending executions.

**unfreeze-assets**
```clarity
(unfreeze-assets owner)
```
Administrative function to unfreeze user assets.

## Read-Only Functions

### Information Retrieval

- `get-execution`: Retrieve execution details by ID
- `get-executor-info`: Get executor information and statistics
- `get-escrow-account`: Retrieve escrow account details
- `get-frozen-assets`: Check frozen asset status
- `get-reputation-score`: Get user reputation information

### Status Checks

- `is-execution-pending`: Check if execution is awaiting action
- `is-asset-frozen`: Verify if assets are currently frozen
- `get-executor-success-rate`: Calculate executor performance metrics

### Platform Statistics

- `get-platform-stats`: Overall platform metrics and counters

## Integration Guide

### With Arbiter Contracts

Justicor is designed to work seamlessly with dispute resolution contracts:

1. **Dispute Resolution**: Arbiter contract resolves disputes
2. **Notification**: Arbiter calls `notify-dispute-resolved`
3. **Automatic Execution**: Justicor creates and queues execution
4. **Executor Action**: Authorized executors perform the justice action

### Executor Workflow

1. **Registration**: Submit application with stake
2. **Authorization**: Admin approval required
3. **Execution**: Monitor pending executions and execute
4. **Tracking**: Performance metrics automatically updated

## Security Features

### Access Control
- Multi-level authorization system
- Contract owner privileges for administrative functions
- Executor authorization requirements
- Arbiter contract integration controls

### Asset Protection
- Stake requirements for executors
- Escrow mechanisms for dispute funds
- Emergency controls for asset unfreezing
- Balance verification before transfers

### Audit Trail
- Comprehensive event logging
- Execution status tracking
- Performance metrics collection
- Historical record maintenance

## Economic Model

### Executor Incentives
- Stake-based participation
- Performance tracking and reputation
- Success rate monitoring
- Administrative oversight

### Platform Sustainability
- Minimal resource requirements
- Efficient execution mechanisms
- Scalable architecture design

## Contract Deployment

The contract deploys with the following initial configuration:
- Minimum executor stake: 0.5 STX (500,000 microSTX)
- Contract owner: Deploying principal
- Initial counters: All set to 1

## Event Logging

Justicor emits comprehensive events for monitoring and integration:

- `execution-created`: New execution orders
- `execution-completed`: Successful executions
- `execution-failed`: Failed execution attempts
- `executor-registered`: New executor registrations
- `executor-authorized`: Executor authorizations
- `escrow-created`: New escrow accounts
- `escrow-released`: Escrow fund releases
- `dispute-resolution-received`: Arbiter notifications
