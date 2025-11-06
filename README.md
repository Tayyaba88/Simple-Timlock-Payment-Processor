# EscrowPayments — Solidity Smart Contract

### Deployment (BSC Testnet)

A testing instance of the **EscrowPayments** contract has been deployed on the **BSC Testnet** for demonstration and verification purposes.  
Main key flows — including `pay()` and `withdraw()` — were successfully tested using ERC-20 token transfers and the testing 12minutes timelock withdrawal logic.

- **Network:** BSC Testnet (Chain ID: 97)  
- **Contract Address:** `0x7439A88569EDe4220E1D92f9C12dbc66634f49dd`  
- **Test Token Address:** `0x746684AA1884E58afc9ac4C8EdCFeDdAe9088079`  

You can verify the deployment and transactions on **[BscScan Testnet](https://testnet.bscscan.com/)** using the above addresses.

---

### Overview
This contract was written as part of an engineering assessment to demonstrate **design thinking**, **secure architecture**, and **production-grade coding practices** rather than just writing a simple timelock based payment processor for erc20.

The given task was intentionally simple — to:
1. Accept ERC-20 token payments.
2. Emit a `PaymentReceived` event.
3. Allow a merchant to withdraw funds only after a 24-hour timelock.

Instead of limiting the solution to a few lines of Solidity, I approached it as a **realistic, extensible payment processor**, focusing on how such a system would be built in production with upgradeability, safety, and flexibility in mind.

---

### Design Approach

#### 🧩 1. Upgradeable Architecture (UUPS)
The contract follows the **UUPS upgradeable pattern**, allowing future extensions (e.g., fee logic, tax tokens, or additional admin safeguards) without redeploying or losing state.  
This design decision supports **continuous improvement** — a real-world necessity for evolving ecosystems.

#### 🔐 2. Off-Chain Authorization (EIP-712)
Rather than maintaining a large on-chain whitelist, payments are authorized via **EIP-712 typed signatures**.  
This enables:s
- Lightweight off-chain verification.
- Reduced gas costs.
- Decentralized, flexible authorization for multiple merchants or partners.

#### ⏱️ 3. 24-Hour Escrow Snapshot
Each payment stores its own `releaseAt` timestamp (`createdAt + timelock`) to ensure **immutability of user expectations**.  
Even if the global `timeLock` variable changes, existing payments retain their original 24-hour/ or 12 minutes delay.

#### 🧰 4. Security Layers
- **ReentrancyGuard** prevents nested withdrawal attacks.  
- **Pausable** allows freezing all operations if a vulnerability or exploit is discovered.  
- **SafeERC20** ensures correct token handling across all ERC-20 variants.  
- **Custom Errors** (e.g., `TooEarlyToClaim`, `InvalidSigner`) improve gas efficiency and readability.

#### 💡 5. Token Compatibility
The contract is compatible with **all standard ERC-20 tokens**.  
For special token types like **taxed / deflationary tokens**, logic can easily be extended in future upgrades (for example, using balance-delta accounting).  
Because the contract is **UUPS upgradeable**, these additions can be deployed without disrupting existing data, while having less impact on storage.

---

### Governance & Fund Safety

I deliberately **did not add any direct admin withdrawal or drain functions**.  
This maintains **trustless custody** — no single party can remove user funds.  

However, the design anticipates transparent recovery or emergency options that can be added later **after audit and community approval**, such as:
- A **multisig-controlled emergency sweep**.
- A **timelocked recovery upgrade**.
- **Refund-to-payer** flows if the contract is paused.

The absence of these features now is intentional — security and transparency first, governance next.

---

### Key Takeaways

| Goal                     | Implementation                                       |
| ------------------------ | ---------------------------------------------------- |
| Accept ERC-20 payments   | `pay()` using SafeERC20                              |
| Emit PaymentReceived     | Done on each payment                                 |
| Enforce 24-hour timelock | Per-payment `releaseAt` snapshot                     |
| Merchant withdrawal      | `withdraw()` after timelock                          |
| Secure architecture      | ReentrancyGuard, Pausable, Custom Errors             |
| Future extensibility     | UUPS upgradeable proxy pattern                       |
| Transparent governance   | No drain functions, future multisig/timelock support |

---

### Final Notes
This contract aims to reflect **how smart contract can be engineered** when building for real ecosystems — balancing minimalism with forward-compatibility and strong security principles nd gas optimizations

It can safely operate as a standalone escrow for any **non-taxed ERC-20 token** today, and it’s structured to evolve into a complete decentralized payment layer tomorrow.

---

# Deployment and Usage Guide

### Prerequisites

You will need Node.js version 18 or higher, npm or yarn, Hardhat installed either globally or locally, and a funded wallet private key for deployment on a testnet or mainnet.

### Environment Setup

- Copy the example environment file by running cp .env.example .env
- Do not commit the .env file. Keep your private keys secure.

### Deploying the Contract

- Compile the contracts using
    
```bash
$ npx hardhat compile
```

- Note that when running compile, doDoc is enabled to generate documentation, while you can disable it through hardhat configuration.

- Deploy the proxy contract using 
  
```bash
$ npx hardhat run scripts/deploy.js
```
Copy the proxy address from the console. This will be your active contract address.

### Verifying the Contract
Verify the implementation contract using 

```bash
$ npx hardhat verify
```

### Generating Payment Signatures
- In the folder **signature_script/generatePaymentRequest.js** you can create EIP-712 payment signatures to interact with the contract.
- To generate run
```bash
$ node signature_script/generatePaymentRequest.js
```
- Make sure the same signer address is added on-chain using addSigner(address).
- Run the script using npx hardhat run scripts/signature/generatePaymentRequest.js
- The output will include encodedData and signature which can be used in the pay(encodedData, signature) function on-chain.

### Example Workflow

- Deploy the EscrowPayments contract.

- Add backend signers using addSigner(address).
  
- Before initiating a payment, the user must **approve** the **EscrowPayments** contract to spend their tokens on frontend.

- Generate signed payment requests using generatePaymentRequest.js.

- sers call pay(encodedData, signature) to make token payments.

- Merchants withdraw funds after 24 hours using withdraw(paymentId).


### Security Notes
- There are no admin drain functions in the contract.
- Funds are fully non-custodial, and the owner cannot withdraw escrowed balances.
- The pause() function can be used to stop all actions during an emergency.
- Future governance features like multisig or timelocked actions can be added through upgrades.
- Always test on testnets before deploying to mainnet.



Author: Tayyaba S.
Version: 1.1
License: MIT
