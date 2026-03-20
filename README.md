# SwapNFT Hackathon Project

A simple swap pool / NFT swapper smart contract system built for the hackathon. This repository uses Foundry for smart contract development, testing, and deployment.

## Project Overview

This hackathon project implements a Uniswap v4 hook + NFT incentive mechanism called SwapImpact.

### What it does

- Users swap tokens in a Uniswap v4 dynamic-fee pool.
- A hook measures post-swap price impact and awards a tiered, soulbound NFT to the swapper.
- For the next swap, the hook burns the NFT and applies a fee discount based on tier.

### Core Contracts

- `SwapImpactFeesHook.sol` — dynamic fee hook that snapshots sqrt-price, calculates price impact, mints/burns NFTs, and applies discounts.
- `SwapImpactNFT.sol` — soulbound NFT contract that tracks per-user tier NFTs and prevents transfer.
- `HelperConfig.s.sol` — chain pool manager config mapping for multi-chain deployment.

### Tier Structure

| Tier | Impact Range | Fee Discount |
|------|--------------|--------------|
| TIER_1 | 0.00% – 0.10% | 20% |
| TIER_2 | 0.10% – 0.50% | 40% |
| TIER_3 | 0.50% – 1.00% | 60% |
| TIER_4 | 1.00% – 2.00% | 75% |
| TIER_5 | >2.00% | 90% |

### Architecture

1. Deploy `SwapImpactNFT` and `SwapImpactFeesHook` to your pool.
2. Enable the hook for swap operations in Uniswap v4 pool.
3. Users swap through router and pass their EOA in `hookData` (abi-encoded address).
4. Before swap: existing tier NFT burned and discount applied.
5. After swap: new impact tier computed and NFT minted for next swap.

1. Install Foundry (if not installed):

```bash
curl -L https://foundry.paradigm.xyz | bash
foundryup
```

2. Install dependencies (if any) and build:

```bash
forge build
```

3. Run tests:

```bash
forge test
```

4. Start local node:

```bash
anvil
```

5. Deploy locally:

```bash
forge script script/SwapImpactDeploy.s.sol:SwapImpactDeploy --broadcast --fork-url http://localhost:8545
```

6. Run the full pool flow (create pool, add liquidity, swap):

```bash
forge script script/PoolFlow.s.sol:PoolFlow --broadcast --fork-url http://localhost:8545
```

## Helper Config

Update `script/HelperConfig.s.sol` for chain-specific pool manager addresses. The file now includes chain constants and mappings for:
- Ethereum (1)
- Unichain (130)
- Optimism (10)
- Base (8453)
- Unichain Sepolia (1301)
- Sepolia (11155111)
- Base Sepolia (84532)

## Common Commands

```bash
forge build
forge test
forge fmt
forge snapshot
anvil
```

## Makefile Commands

The project includes a Makefile with convenient shortcuts for common tasks:

- `make build` — Build the contracts
- `make test` — Run all tests
- `make format` — Format the code
- `make snapshot` — Generate gas snapshots
- `make anvil` — Start local Anvil node
- `make deploy-local` — Deploy to local Anvil node
- `make deploy` — Deploy to specified network (requires NETWORK_ARGS)
- `make clean` — Clean build artifacts
- `make install` — Install dependencies
- `make update` — Update dependencies
- `make remove` — Remove git submodules

For deployment to specific networks, use the appropriate target or set NETWORK_ARGS:

```bash
make deploy NETWORK_ARGS="--rpc-url $RPC_URL --private-key $PRIVATE_KEY --broadcast"
```

## Deploy on Mainnet/Testnet

Set `RPC_URL` and `PRIVATE_KEY` in your shell, then run:

```bash
forge script script/SwapImpactDeploy.s.sol:SwapImpactDeploy --rpc-url $RPC_URL --private-key $PRIVATE_KEY --broadcast
```

## Pool Flow Script

The `PoolFlow.s.sol` script demonstrates a complete flow for creating a pool, adding liquidity, and performing a swap with the SwapImpact hook:

1. Deploys two test ERC20 tokens (TokenA and TokenB).
2. Deploys the SwapImpactNFT and SwapImpactFeesHook contracts.
3. Creates and initializes a Uniswap v4 pool with dynamic fees and the hook enabled.
4. Adds liquidity to the pool.
5. Performs a swap, triggering the hook's price impact calculation and NFT minting.

Run the pool flow script locally:

```bash
forge script script/PoolFlow.s.sol:PoolFlow --broadcast --fork-url http://localhost:8545
```

This script is useful for testing the full integration of the SwapImpact system in a local environment.

- Keep contract interfaces small and gas-efficient
- Use `forge test --match-path test/YourTest.t.sol` for targeted tests
- Use `forge snapshot` and `forge snapshot --gas-report` for gas checks
- Use `cast` to interact quickly:

```bash
cast send <contract> "functionName(...)" --private-key $PRIVATE_KEY --rpc-url $RPC_URL
```

## Useful References

- Foundry Book: https://book.getfoundry.sh/
- Solidity docs: https://docs.soliditylang.org/

---

This README is tailored for this hackathon project and includes the core workflow you need to iterate fast and deploy.
