# 🏦 DeFi StableCoin — Project Structure

This repository follows **Foundry best practices** and clean separation of concerns.
The codebase is organized into three main directories:

* `src/` → Smart contracts (core protocol logic)
* `script/` → Deployment & interaction scripts
* `test/` → Unit and integration tests

This structure improves **readability**, **maintainability**, and **auditability**.

---

## 📁 `src/` — Smart Contracts

## 🔑 Core Functions & Protocol Patterns

This section highlights the **most relevant functions** and the **key design patterns** used in the protocol. Together, they define the core behavior, security guarantees, and DeFi best practices of the stablecoin system.

---

## 🧩 Core User Functions

### 🏦 Collateral Management

These functions handle user collateral deposits and withdrawals.

* **`depositCollateral(token, amount)`**
  Allows users to deposit approved collateral tokens into the protocol.
  Updates internal accounting and increases the user’s collateral balance.

* **`redeemCollateral(token, amount)`**
  Allows users to withdraw collateral, provided their position remains healthy after redemption.

* **`depositCollateralAndMintDsc(token, collateralAmount, dscAmount)`**
  Convenience function that deposits collateral and mints stablecoins in a single transaction.

* **`redeemCollateralForDsc(token, collateralAmount, dscAmount)`**
  Burns stablecoins and redeems collateral atomically, improving UX and reducing transaction count.

---

### 💵 Stablecoin Minting & Burning

These functions control the supply of the stablecoin and enforce collateralization rules.

* **`mintDsc(amount)`**
  Mints new stablecoins for the user, only if their position maintains a healthy collateral ratio.

* **`burnDsc(amount)`**
  Burns stablecoins from the user’s balance, reducing their outstanding debt.

> 🔒 **Access Control Pattern**
> The stablecoin token itself can only be minted or burned by the protocol engine contract, preventing unauthorized supply changes.

---

### ⚠️ Liquidation Mechanics

Liquidation functions protect the system from undercollateralized positions.

* **`liquidate(collateralToken, user, debtToCover)`**
  Allows third parties to liquidate unhealthy positions:

  * The liquidator burns stablecoins to cover part of the user’s debt
  * In return, the liquidator receives the user’s collateral at a discount (liquidation bonus)

This mechanism ensures protocol solvency and incentivizes external keepers to maintain system health.

---

## 📊 Pricing & Risk Calculations

### 🔮 Oracle Integration

* **`getUsdValue(token, amount)`**
  Converts collateral amounts into USD using Chainlink Price Feeds.

* **`getTokenAmountFromUsd(token, usdAmount)`**
  Converts USD-denominated values back into collateral token amounts.

> 🧠 **Oracle Pattern**
> The protocol relies on decentralized price feeds to ensure accurate and manipulation-resistant valuations.

---

### ❤️ Health Factor

* **`getHealthFactor(user)`**
  Computes the safety of a user’s position based on:

  * Total collateral value
  * Total debt
  * Liquidation threshold

If the health factor drops below `1`, the position becomes eligible for liquidation.

---

## 🧠 Key Design Patterns

### 1️⃣ Overcollateralization

The protocol enforces **overcollateralization**, meaning the USD value of deposited collateral must always exceed the value of minted stablecoins.

This ensures:

* Stability of the peg
* System solvency during market volatility

---

### 2️⃣ Checks-Effects-Interactions (CEI)

All state-changing functions follow the **CEI pattern**:

1. Validate inputs and invariants
2. Update internal state
3. Perform external calls (token transfers)

This reduces the risk of reentrancy attacks.

---

### 3️⃣ Custom Errors

The protocol uses **custom errors instead of `require` strings** to reduce gas costs and improve clarity.

```solidity
error DSCEngine__HealthFactorTooLow();
```

---

### 4️⃣ Immutable & Constant Variables

Critical configuration values (e.g. liquidation threshold, precision constants) are declared as `immutable` or `constant` to:

* Reduce gas costs
* Prevent accidental modification

---

### 5️⃣ Engine Pattern (Controller Contract)

The system is split into:

* **Stablecoin token contract** (ERC20)
* **Engine contract** (business logic)

This separation:

* Improves auditability
* Simplifies upgrades
* Prevents logic from being mixed with token mechanics

---

### 6️⃣ Pull-over-Push Payments

The protocol avoids pushing funds automatically and instead requires explicit user interaction for withdrawals, minimizing external call risks.

---

## 🧪 Testing Philosophy

These patterns and functions are thoroughly tested using:

* Unit tests for edge cases and revert conditions
* Integration tests for full protocol flows
* Invariant-style assumptions (collateral ≥ debt)

---

## 📁 `script/` — Deployment & Interactions

The `script/` directory contains **Foundry scripts** used to deploy and interact with the protocol.

These scripts are written in Solidity and executed using `forge script`.

### 🎯 Purpose

* Deploy contracts consistently across networks
* Configure protocol parameters
* Perform post-deployment setup
* Interact with the system without manual calls

---

### Common script types

#### 🚀 Deployment Scripts

Used to deploy:

* The stablecoin token
* The engine / controller contract
* Any required mocks or helpers

Example responsibilities:

* Select correct price feed addresses per network
* Deploy contracts in the correct order
* Transfer ownership or permissions

---

#### 🔁 Interaction Scripts

Used for:

* Depositing collateral
* Minting stablecoins
* Redeeming collateral
* Debugging and manual testing

These scripts make it easy to:

* Reproduce protocol flows
* Test real transactions
* Interact with testnets or mainnet

---

### Why scripts matter

* Eliminate human error during deployment
* Ensure reproducibility
* Provide clear documentation of system flows

---

## 📁 `test/` — Testing Suite

The `test/` directory contains **all automated tests**, written using **Foundry’s forge-std framework**.

Tests are typically split into **unit tests** and **integration tests**.

---

### 🧪 Unit Tests

Focus on **isolated components** and individual contract behavior.

Typical unit test goals:

* Validate access control
* Test revert conditions
* Verify calculations
* Ensure state transitions are correct

Examples:

* Minting fails if collateral is insufficient
* Only owner can call restricted functions
* Price feed conversions are accurate

---

### 🔗 Integration Tests

Test **full protocol flows** involving multiple contracts.

Typical integration scenarios:

* Deposit collateral → mint stablecoin
* Burn stablecoin → redeem collateral
* Price changes affect health factor
* System invariants remain valid

Integration tests ensure:

* Contracts work correctly together
* No hidden edge cases across components

---

### 🧰 Testing Tools Used

* `forge-std/Test`
* Cheatcodes (`vm.prank`, `vm.warp`, `vm.expectRevert`, etc.)
* Mock price feeds
* Forked networks (optional)

---

## 🧠 Design Philosophy

* **Separation of concerns**

  * Logic → `src`
  * Deployment & ops → `script`
  * Verification → `test`
* **Deterministic deployments**
* **High test coverage**
* **Audit-friendly layout**

This structure closely matches professional DeFi repositories and audit expectations.

---

## ✅ Summary

| Folder    | Responsibility                      |
| --------- | ----------------------------------- |
| `src/`    | Core stablecoin protocol logic      |
| `script/` | Deployment & interaction automation |
| `test/`   | Unit & integration testing          |
