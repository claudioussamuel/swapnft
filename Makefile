-include .env

.PHONY: all clean build test format anvil deploy help

DEFAULT_ANVIL_KEY := 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80

all: clean build

clean:
	forge clean

build:
	forge build

test:
	forge test

format:
	forge fmt

anvil:
	anvil -m 'test test test test test test test test test test test junk' --block-time 1

help:
	@echo "Usage: make [target]"
	@echo "Targets: clean build test format anvil deploy deploy-local"

deploy:
	@forge script script/SwapImpactDeploy.s.sol:SwapImpactDeploy $(NETWORK_ARGS)

deploy-local:
	@forge script script/SwapImpactDeploy.s.sol:SwapImpactDeploy --rpc-url http://localhost:8545 --private-key $(DEFAULT_ANVIL_KEY) --broadcast

NETWORK_ARGS := --rpc-url http://localhost:8545 --private-key $(DEFAULT_ANVIL_KEY) --broadcast

ifeq ($(findstring --network sepolia,$(ARGS)),--network sepolia)
NETWORK_ARGS := --rpc-url $(SEPOLIA_RPC_URL) --private-key $(PRIVATE_KEY) --broadcast
endif
