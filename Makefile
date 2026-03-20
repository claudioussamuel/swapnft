-include .env

.PHONY: all test clean deploy fund help install snapshot format anvil zktest

DEFAULT_ANVIL_KEY := 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80

all: clean remove install update build

clean:
	forge clean

# Remove modules
remove :; rm -rf .gitmodules && rm -rf .git/modules/* && rm -rf lib && touch .gitmodules && git add . && git commit -m "modules"

install :; forge install https://github.com/Uniswap/v4-periphery && forge install Uniswap/v4-hooks-public


# Update Dependencies
update:; forge update

build:; forge build

zkbuild :; forge build --zksync

test :; forge test

zktest :; foundryup-zksync && forge test --zksync && foundryup

snapshot :; forge snapshot

format :; forge fmt

anvil :; anvil -m 'test test test test test test test test test test test junk' --steps-tracing --block-time 1

zk-anvil :; npx zksync-cli dev start

help:
	@echo "Usage: make [target]"
	@echo "Targets: clean build test format anvil deploy deploy-local deploy-base deploy-optimism deploy-sepolia deploy-unichain deploy-unichain-sepolia"

deploy:
	@forge script script/SwapImpactDeploy.s.sol:SwapImpactDeploy $(NETWORK_ARGS)

deploy-local:
	@forge script script/SwapImpactDeploy.s.sol:SwapImpactDeploy --rpc-url http://localhost:8545 --private-key $(DEFAULT_ANVIL_KEY) --broadcast

NETWORK_ARGS := --rpc-url http://localhost:8545 --private-key $(DEFAULT_ANVIL_KEY) --broadcast
 

ifeq ($(findstring --network sepolia,$(ARGS)),--network sepolia)
NETWORK_ARGS := --rpc-url $(SEPOLIA_RPC_URL) --account $(ACCOUNT) --broadcast --verify --etherscan-api-key $(ETHERSCAN_API_KEY) -vvvv
else
ifeq ($(findstring --network scroll-sepolia,$(ARGS)),--network scroll-sepolia)
NETWORK_ARGS := --rpc-url $(SCROLL_SEPOLIA_RPC_URL) --account $(ACCOUNT) --broadcast --verify --etherscan-api-key $(ETHERSCAN_API_KEY) -vvvv
else
ifeq ($(findstring --network scroll,$(ARGS)),--network scroll)
NETWORK_ARGS := --rpc-url $(SCROLL_RPC_URL) --account $(ACCOUNT) --broadcast --verify --etherscan-api-key $(ETHERSCAN_API_KEY) -vvvv
else
ifeq ($(findstring --network celo,$(ARGS)),--network celo)
NETWORK_ARGS := --rpc-url $(CELO_RPC_URL) --account $(ACCOUNT) --broadcast --verify --etherscan-api-key $(ETHERSCAN_API_KEY) -vvvv
else
ifeq ($(findstring --network base,$(ARGS)),--network base)
NETWORK_ARGS := --rpc-url $(BASE_RPC_URL) --account $(ACCOUNT) --broadcast --verify --etherscan-api-key $(ETHERSCAN_API_KEY) -vvvv
else
NETWORK_ARGS := --rpc-url http://localhost:8545 --private-key $(DEFAULT_ANVIL_KEY) --broadcast
endif
endif
endif
endif
endif


deploy-base:
	@forge script script/SwapImpactDeploy.s.sol:SwapImpactDeploy --rpc-url $(BASE_RPC_URL) --account $(ACCOUNT) --broadcast --verify --etherscan-api-key $(ETHERSCAN_API_KEY) -vvvv

deploy-optimism:
	@forge script script/SwapImpactDeploy.s.sol:SwapImpactDeploy --rpc-url $(OPTIMISM_RPC_URL) --account $(ACCOUNT) --broadcast --verify --etherscan-api-key $(ETHERSCAN_API_KEY) -vvvv

deploy-sepolia:
	@forge script script/SwapImpactDeploy.s.sol:SwapImpactDeploy --rpc-url $(SEPOLIA_RPC_URL) --account $(ACCOUNT) --broadcast --verify --etherscan-api-key $(ETHERSCAN_API_KEY) -vvvv

deploy-unichain:
	@forge script script/SwapImpactDeploy.s.sol:SwapImpactDeploy --rpc-url $(UNICHAIN_RPC_URL) --account $(ACCOUNT) --broadcast --verify --etherscan-api-key $(ETHERSCAN_API_KEY) -vvvv

deploy-unichain-sepolia:
	@forge script script/SwapImpactDeploy.s.sol:SwapImpactDeploy --rpc-url $(UNICHAIN_SEPOLIA_RPC_URL) --account $(ACCOUNT) --broadcast --verify --etherscan-api-key $(ETHERSCAN_API_KEY) -vvvv

