# ArbitrageFlow

An automated market maker (AMM) pool designed to incentivize and capture synthetic Bitcoin arbitrage opportunities across linked markets on the Stacks blockchain. The protocol enables liquidity providers to earn fees from arbitrage trades while maintaining an efficient price discovery mechanism.

## Overview

ArbitrageFlow is a specialized AMM pool built in Clarity for the Stacks blockchain that facilitates trading between STX and synthetic Bitcoin (sBTC). The protocol features:

- Constant product AMM model (x * y = k)
- Reduced fees for arbitrage trades to encourage price correction
- Oracle integration for cross-market price tracking
- LP token system for liquidity providers
- Arbitrage trade tracking and analytics

## Features

### Core Functionality

- **Liquidity Pool Management**: Add and remove liquidity with proportional LP token minting/burning
- **Token Swaps**: Bi-directional swaps between STX and sBTC with configurable fees
- **Arbitrage Incentives**: Special execution path with reduced fees (0.5% bonus) for arbitrage traders
- **Oracle Price Feeds**: Authorized oracles can update market prices for arbitrage detection
- **Fee Collection**: Protocol fees collected from all swaps for sustainability
- **Position Tracking**: Detailed tracking of LP positions and arbitrage trades

### Security Features

- Owner-controlled initialization and administration
- Authorized oracle system for price updates
- Slippage protection on all swaps and liquidity operations
- Minimum liquidity requirements
- Fee caps (maximum 10%)

## Technical Specifications

### Blockchain
- **Network**: Stacks
- **Language**: Clarity v3
- **Token Standard**: SIP-010 Fungible Token (LP tokens)

### Key Parameters

| Parameter | Value | Description |
|-----------|-------|-------------|
| Default Swap Fee | 0.3% (30 basis points) | Standard fee on all swaps |
| Max Swap Fee | 10% (1000 basis points) | Maximum allowable swap fee |
| Arbitrage Bonus | 0.5% (50 basis points) | Fee discount for arbitrage trades |
| Minimum Liquidity | 1000 units | Prevents division by zero |

### Contract Constants

```clarity
err-owner-only: u100
err-insufficient-balance: u101
err-invalid-amount: u102
err-slippage-exceeded: u103
err-pool-not-initialized: u104
err-already-initialized: u105
err-invalid-price: u106
err-unauthorized: u107
err-invalid-fee: u108
```

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.0 or higher
- [Node.js](https://nodejs.org/) v18 or higher (for testing)
- Stacks wallet for deployment

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd ArbitrageFlow
```

2. Navigate to the contract directory:
```bash
cd ArbitrageFlow_contract
```

3. Install dependencies:
```bash
npm install
```

4. Verify contract syntax:
```bash
clarinet check
```

5. Run tests:
```bash
npm test
```

## Usage Examples

### Initializing the Pool

Only the contract owner can initialize the pool with initial liquidity:

```clarity
(contract-call? .ArbitrageFlow initialize-pool u1000000 u100)
```

This deposits 1,000,000 STX and 100 sBTC as initial liquidity.

### Adding Liquidity

Users can add liquidity to receive LP tokens:

```clarity
(contract-call? .ArbitrageFlow add-liquidity
    u500000    ;; STX amount
    u50        ;; sBTC amount
    u1000      ;; Minimum LP shares to receive
)
```

### Removing Liquidity

Burn LP tokens to withdraw proportional liquidity:

```clarity
(contract-call? .ArbitrageFlow remove-liquidity
    u1000      ;; LP shares to burn
    u450000    ;; Minimum STX to receive
    u45        ;; Minimum sBTC to receive
)
```

### Swapping STX for sBTC

```clarity
(contract-call? .ArbitrageFlow swap-stx-for-sbtc
    u10000     ;; STX to swap
    u0         ;; Minimum sBTC out (slippage protection)
)
```

### Swapping sBTC for STX

```clarity
(contract-call? .ArbitrageFlow swap-sbtc-for-stx
    u1         ;; sBTC to swap
    u9000      ;; Minimum STX out (slippage protection)
)
```

### Executing Arbitrage Trade

Arbitrage trades receive a fee discount:

```clarity
(contract-call? .ArbitrageFlow execute-arbitrage
    u50000     ;; STX to swap
    u4         ;; Minimum sBTC out
)
```

### Querying Pool State

Get current reserves:
```clarity
(contract-call? .ArbitrageFlow get-reserves)
;; Returns: {stx-reserve: uint, sbtc-reserve: uint}
```

Get pool price:
```clarity
(contract-call? .ArbitrageFlow get-pool-price)
;; Returns: (ok uint) - STX per sBTC
```

Calculate swap output:
```clarity
(contract-call? .ArbitrageFlow calculate-stx-to-sbtc u10000)
;; Returns: {sbtc-out: uint, fee: uint, price-impact: uint}
```

Check arbitrage opportunity:
```clarity
(contract-call? .ArbitrageFlow get-arbitrage-opportunity)
;; Returns: {pool-price, market-price, price-diff, percentage-diff}
```

Get pool statistics:
```clarity
(contract-call? .ArbitrageFlow get-pool-stats)
```

## Contract Functions Documentation

### Administrative Functions

#### `initialize-pool`
```clarity
(define-public (initialize-pool (initial-stx uint) (initial-sbtc uint)))
```
Initializes the pool with initial liquidity. Can only be called once by the contract owner.

**Parameters:**
- `initial-stx`: Initial STX amount to deposit
- `initial-sbtc`: Initial sBTC amount to deposit

**Returns:** `(ok true)` on success

**Errors:**
- `err-owner-only`: Caller is not the contract owner
- `err-already-initialized`: Pool already initialized
- `err-invalid-amount`: Amount is zero or invalid

#### `authorize-oracle`
```clarity
(define-public (authorize-oracle (oracle principal)))
```
Grants oracle privileges to an address. Owner only.

#### `revoke-oracle`
```clarity
(define-public (revoke-oracle (oracle principal)))
```
Revokes oracle privileges from an address. Owner only.

#### `set-swap-fee`
```clarity
(define-public (set-swap-fee (new-fee uint)))
```
Updates the swap fee rate (in basis points). Owner only. Maximum 1000 (10%).

### Liquidity Provider Functions

#### `add-liquidity`
```clarity
(define-public (add-liquidity (stx-amount uint) (sbtc-amount uint) (min-shares uint)))
```
Adds liquidity to the pool and mints LP tokens.

**Returns:** `(ok uint)` - Number of LP shares minted

#### `remove-liquidity`
```clarity
(define-public (remove-liquidity (shares uint) (min-stx uint) (min-sbtc uint)))
```
Burns LP tokens and withdraws proportional liquidity.

**Returns:** `(ok {stx-amount: uint, sbtc-amount: uint})`

### Trading Functions

#### `swap-stx-for-sbtc`
```clarity
(define-public (swap-stx-for-sbtc (stx-in uint) (min-sbtc-out uint)))
```
Swaps STX for sBTC with standard fee.

**Returns:** `(ok uint)` - sBTC amount received

#### `swap-sbtc-for-stx`
```clarity
(define-public (swap-sbtc-for-stx (sbtc-in uint) (min-stx-out uint)))
```
Swaps sBTC for STX with standard fee.

**Returns:** `(ok uint)` - STX amount received

#### `execute-arbitrage`
```clarity
(define-public (execute-arbitrage (stx-in uint) (min-sbtc-out uint)))
```
Executes arbitrage trade with reduced fee. Tracks trade details and profit margins.

**Returns:** `(ok {sbtc-out: uint, trade-id: uint})`

### Oracle Functions

#### `update-market-price`
```clarity
(define-public (update-market-price (new-price uint)))
```
Updates the oracle market price. Authorized oracles only.

**Parameters:**
- `new-price`: New market price in STX per sBTC

### Read-Only Functions

#### `get-reserves`
Returns current pool reserves.

#### `get-pool-price`
Returns current pool price (STX per sBTC).

#### `get-market-price`
Returns oracle market price and last update block.

#### `get-arbitrage-opportunity`
Calculates price differential between pool and market prices.

#### `get-lp-position`
```clarity
(define-read-only (get-lp-position (lp principal)))
```
Returns LP position details for an address.

#### `get-arbitrage-trade`
```clarity
(define-read-only (get-arbitrage-trade (trade-id uint)))
```
Returns details of a specific arbitrage trade.

#### `get-pool-stats`
Returns comprehensive pool statistics including reserves, fees, and volume.

#### `calculate-stx-to-sbtc`
Calculates expected output for STX to sBTC swap including fees and price impact.

#### `calculate-sbtc-to-stx`
Calculates expected output for sBTC to STX swap including fees and price impact.

#### `is-authorized-oracle`
Checks if an address is an authorized oracle.

## Deployment Guide

### Local Development (Devnet)

1. Start Clarinet console:
```bash
clarinet console
```

2. Deploy and initialize:
```clarity
(contract-call? .ArbitrageFlow initialize-pool u1000000 u100)
```

### Testnet Deployment

1. Configure testnet settings in `settings/Testnet.toml`

2. Deploy using Clarinet:
```bash
clarinet deploy --testnet
```

3. Initialize the pool through a transaction

### Mainnet Deployment

1. Audit the contract thoroughly
2. Configure mainnet settings in `settings/Mainnet.toml`
3. Deploy using:
```bash
clarinet deploy --mainnet
```

4. Initialize pool with appropriate liquidity
5. Authorize trusted oracles
6. Verify contract on explorer

## Security Considerations

### Access Control
- Only the contract owner can initialize the pool, set fees, and manage oracles
- Oracle price updates are restricted to authorized addresses
- No emergency pause mechanism - consider for production

### Economic Security
- Slippage protection required on all user-facing functions
- Fee caps prevent excessive extraction
- Minimum liquidity prevents manipulation
- LP tokens represent proportional ownership

### Known Limitations
- Square root approximation used for LP token calculations (simplified for gas efficiency)
- No reentrancy protection needed (Clarity language prevents by design)
- Oracle price updates are not automatically verified against pool price
- No multi-signature support for owner operations

### Audit Recommendations

Before mainnet deployment:
1. Conduct professional smart contract audit
2. Perform economic modeling and stress testing
3. Implement monitoring for arbitrage profitability
4. Consider adding emergency pause functionality
5. Test oracle integration thoroughly
6. Verify LP token calculation precision at scale
7. Test edge cases (zero liquidity scenarios, large trades)

### Best Practices

- Always use slippage parameters appropriate for market conditions
- Monitor oracle price freshness before arbitrage execution
- Liquidity providers should understand impermanent loss risks
- Start with small trades to verify contract behavior
- Keep oracle keys secure with hardware wallets
- Regular monitoring of pool reserves and fee collection

## Architecture

### AMM Model
ArbitrageFlow uses a constant product market maker (CPMM) model:
```
x * y = k
```
Where:
- `x` = STX reserve
- `y` = sBTC reserve
- `k` = constant product

### Fee Structure
- Standard swaps: 0.3% fee
- Arbitrage trades: 0.3% - 0.5% = -0.2% effective fee (net bonus)
- Fees accrue to the pool (benefit LPs)
- Protocol fee tracking for potential future treasury

### LP Token Economics
LP tokens are minted proportionally to deposits:
- Initial deposit: `sqrt(stx_amount * sbtc_amount)`
- Subsequent deposits: `min(stx_amount * total_supply / stx_reserve, sbtc_amount * total_supply / sbtc_reserve)`

## Contributing

Contributions are welcome! Please follow these guidelines:

1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass
5. Submit a pull request

## License

This project is provided as-is for educational and development purposes. Review and audit the code thoroughly before any production use.

## Support

For questions and support:
- Review the contract code and comments
- Check Clarity language documentation
- Consult Stacks blockchain resources

## Disclaimer

This smart contract is provided as-is without warranties. Users should:
- Conduct their own security audits
- Understand the risks of DeFi protocols
- Never invest more than they can afford to lose
- Verify all transactions before execution

Automated market makers involve complex risks including impermanent loss, smart contract vulnerabilities, and market manipulation. Use at your own risk.
