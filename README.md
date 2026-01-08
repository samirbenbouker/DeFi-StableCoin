# 🏦 DeFi StableCoin — Project Structure

This repository follows **Foundry best practices** and clean separation of concerns.
The codebase is organized into three main directories:

* `src/` → Smart contracts (core protocol logic)
* `script/` → Deployment & interaction scripts
* `test/` → Unit and integration tests

This structure improves **readability**, **maintainability**, and **auditability**.

---

## 📁 `src/` — Smart Contracts

The `src/` directory contains **all production smart contracts** that define the stablecoin protocol.

This includes:

* The stablecoin token itself
* The engine / core logic
* Interfaces, libraries, and helpers

### 🎯 Purpose

* Define **protocol rules**
* Enforce **collateralization**
* Control **minting and burning**
* Interact with **price oracles**
* Maintain system invariants

### Typical responsibilities

* Validate collateral deposits
* Calculate USD value using price feeds
* Mint / burn stablecoins
* Handle liquidation logic (if present)
* Expose view functions for protocol state

All contracts in `src/` are expected to be:

* Deterministic
* Gas-efficient
* Fully tested
* Ready for deployment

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
