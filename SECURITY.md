# 🧠 DripJackpot Bug Bounty Program

We’re opening **DripJackpot** for public review and community security testing.  
Found something suspicious? Report it responsibly and earn rewards 💰

---

## 🔎 Scope

The following smart contracts are **in-scope** for the bounty program:

- `src/Faucet.sol`
- `src/Raffle.sol`
- `src/DripJackpot.sol`

Out of scope:

- Test files (`/test`)
- Mock contracts (`/test/mocks`)
- Deployment scripts (`/script`)

---

## 💰 Reward Tiers

| Severity     | Example                                         | Reward                     |
| ------------ | ----------------------------------------------- | -------------------------- |
| **Critical** | Funds drain, re-entrancy, broken access control | **20 Sepolia Testnet ETH** |
| **High**     | Incorrect payout logic, wrong winner selection  | **10 Sepolia Testnet ETH** |
| **Medium**   | Timing or pause/resume logic flaws              | **5 Sepolia Testnet ETH**  |
| **Low**      | Gas inefficiency, typo, minor issue             | **1 Sepolia Testnet ETH**  |

Rewards will be distributed manually via **testnet ETH**.

---

## 🧾 How to Report

1. Open a **GitHub Issue** using the template **“🧠 Security Issue Submission.”**
2. Include:
   - Vulnerable contract + line number(s)
   - Attack vector or proof of concept
   - Expected vs actual behavior
   - Suggested fix (if possible)
3. Tag it with the **`security`** label.

OR  
Send a private report to [vijay@softment.com](mailto:vijay@softment.com) or DM [@vijay_softment](https://x.com/vijay_softment) on X.

---

## 🧍‍♂️ Acknowledgements

All verified contributors and security researchers will be credited on  
**[softment.com](https://www.softment.com)** and in the main **DripJackpot README**.

Your contributions help us make Web3 safer for everyone ✨
