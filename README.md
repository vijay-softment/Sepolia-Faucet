# DripJacket — Faucet + Weekly Raffle (Upgradeable, Sepolia-ready)

DripJacket is a smart-contract system combining a **daily faucet** and a **weekly raffle**, all orchestrated through an upgradeable **DripJacket Coordinator**. It is fully compatible with **Chainlink VRF v2.5** for randomness and **Chainlink Automation** for periodic upkeep.

---

## Overview

### Components

1. **Faucet.sol**

   - Sends small daily ETH drips to any address.
   - Enforces a 24-hour cooldown per recipient.
   - Anyone can fund the faucet.

2. **Raffle.sol**

   - Weekly rounds with a fixed `entryFee`.
   - 90% of the pot goes to the winner (selected by Chainlink VRF).
   - 10% goes to the faucet to maintain liquidity.
   - One entry per address per round.

3. **DripJacket.sol**
   - A unified controller and proxy-friendly interface.
   - Forwards calls to Faucet and Raffle.
   - Allows the owner to pause/unpause, adjust values, and monitor balances.

---

## Architecture

```text
Users → DripJacket Proxy → Faucet / Raffle Logic

       Faucet: claimFor(address)
          ↓
       Raffle: enter(), weekly VRF draw
          ↓
   Winner receives 90%, Faucet gets 10%
```

---

## Features

- 🪙 **Daily Faucet**: One free ETH drip per day per address.
- 🎟️ **Weekly Raffle**: 7-day round, one entry per user.
- 🧩 **UUPS Upgradeable**: Future-proof architecture using OpenZeppelin upgradeable modules.
- 🔒 **Secure**: Reentrancy guard, pausability, ownership-controlled upgrades.
- 🤖 **Chainlink Automation + VRF v2.5**: Automated fair draws.
- 💧 **Self-sustaining Loop**: Raffle donates a small percentage to the faucet.

---

## Getting Started

### Requirements

- [Foundry](https://book.getfoundry.sh/getting-started/installation)
- [Node.js & npm](https://nodejs.org/en/download)
- A Sepolia testnet wallet with some test ETH
- A Chainlink VRF subscription (Sepolia)

---

## Installation

```bash
git clone https://github.com/<your-org>/DripJacket.git
cd DripJacket
forge install
forge build
```

---

## Deployment

The project uses three deploy scripts:

```bash
forge script script/DeployFaucet.s.sol:DeployFaucet --rpc-url $SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast
forge script script/DeployRaffle.s.sol:DeployRaffle --rpc-url $SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast
forge script script/DeployDripJacket.s.sol:DeployDripJacket --rpc-url $SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast
```

Alternatively, you can write a single script that deploys all three sequentially and links addresses automatically.

---

## Interaction Examples (cast CLI)

### Faucet

```bash
# Read current daily amount
cast call $FAUCET "dailyAmount()(uint256)" --rpc-url $RPC

# Fund faucet
cast send $FAUCET --value 1ether --rpc-url $RPC --private-key $PRIVATE_KEY

# Claim for recipient
cast send $FAUCET "claimFor(address)" 0xRecipient --rpc-url $RPC --private-key $PRIVATE_KEY
```

### Raffle

```bash
# Enter the raffle (must match entryFee)
cast send $RAFFLE "enter()" --value 0.1ether --rpc-url $RPC --private-key $PRIVATE_KEY

# Check pot balance
cast call $RAFFLE "pot()(uint256)" --rpc-url $RPC

# Check round info
cast call $RAFFLE "getRound(uint256)" 1 --rpc-url $RPC
```

### DripJacket

```bash
# Claim faucet through coordinator
cast send $JACKET "claimFor(address)" 0xRecipient --rpc-url $RPC --private-key $PRIVATE_KEY

# Enter raffle through coordinator
cast send $JACKET "enterRaffle()" --value 0.1ether --rpc-url $RPC --private-key $PRIVATE_KEY
```

---

## Admin Functions

| Contract   | Function                            | Description                   |
| ---------- | ----------------------------------- | ----------------------------- |
| Faucet     | `setDailyAmount(uint256)`           | Adjust drip amount            |
| Faucet     | `pause()` / `unpause()`             | Temporarily stop/start claims |
| Raffle     | `setEntryFee(uint256)`              | Adjust entry fee              |
| Raffle     | `pause()` / `unpause()`             | Control participation         |
| DripJacket | `pauseFaucet()` / `unpauseRaffle()` | Manage both remotely          |

---

## 🧠 Bug Bounty

We’re opening DripJackpot for community audit.  
🔹 Minor Bug — 0.01 ETH  
🔹 Medium — 0.05 ETH  
🔹 Critical — 0.1 ETH

Report via **GitHub Issues → “🧠 Security Issue Submission”**  
or DM [@vijay_softment](https://x.com/vijay_softment).  
All verified auditors will be featured on **softment.com**.

## License

MIT © 2025 Softment
