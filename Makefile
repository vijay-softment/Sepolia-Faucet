-include .env

.EXPORT_ALL_VARIABLES:

.PHONY: help all clean remove install update build fmt test \
        test-faucet test-raffle test-jacket test-fork cov gas \
        anvil anvil-fork deploy deployFaucet deployRaffle deployJacket deploy-all \
        deploy-fork

# ------------------------------------------------------------------
# Defaults / Keys
# ------------------------------------------------------------------
DEFAULT_ANVIL_KEY := 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
FORK_URL   ?= $(SEPOLIA_RPC_URL)
FORK_BLOCK ?=

# ------------------------------------------------------------------
# Help
# ------------------------------------------------------------------
help:
	@echo ""
	@echo " DripJacket Makefile"
	@echo ""
	@echo " Usage:"
	@echo "   make deploy ARGS=\"--network sepolia\""
	@echo "   make deploy-all ARGS=\"--network sepolia\""
	@echo "   make test-fork FORK_BLOCK=6500000"
	@echo "   make anvil-fork FORK_BLOCK=6500000"
	@echo ""
	@echo " Common targets:"
	@echo "   all            Clean, reinstall deps, update, build"
	@echo "   build / fmt    Compile / format"
	@echo "   test           Run all unit tests"
	@echo "   test-faucet    Run test/Faucet.t.sol"
	@echo "   test-raffle    Run test/Raffle.t.sol"
	@echo "   test-jacket    Run test/DripJacket.t.sol"
	@echo "   test-fork      Run test/fork/SepoliaFork.t.sol (needs SEPOLIA_RPC_URL)"
	@echo "   cov / gas      Coverage / gas snapshot"
	@echo "   anvil          Start local anvil (dev mnemonic)"
	@echo "   anvil-fork     Start anvil forking FORK_URL"
	@echo "   deploy         Deploy Raffle script"
	@echo "   deployFaucet   Deploy Faucet script"
	@echo "   deployRaffle   Deploy Raffle script"
	@echo "   deployJacket   Deploy DripJacket script"
	@echo "   deploy-all     Deploy Faucet → Raffle → DripJacket"
	@echo "   deploy-fork    Dry-run deploy to FORK_URL"
	@echo ""

# ------------------------------------------------------------------
# Pipelines
# ------------------------------------------------------------------
all: clean remove install update build

# ------------------------------------------------------------------
# Hygiene
# ------------------------------------------------------------------
clean  :; forge clean

remove :; rm -rf .gitmodules && rm -rf .git/modules/* && rm -rf lib && touch .gitmodules && git add . && git commit -m "modules" || true

# ------------------------------------------------------------------
# Dependencies (versions match your project)
# ------------------------------------------------------------------
install :; forge install 

update:; forge update

# ------------------------------------------------------------------
# Build / Format / Tests / Reports
# ------------------------------------------------------------------
build :; forge build
fmt   :; forge fmt

test         :; forge test -vv
test-faucet  :; forge test --match-path test/Faucet.t.sol -vv
test-raffle  :; forge test --match-path test/Raffle.t.sol -vv
test-jacket  :; forge test --match-path test/DripJacket.t.sol -vv

# Fork tests (dedicated file)
test-fork:
	@if [ -z "$(FORK_URL)" ]; then echo "Missing FORK_URL (or SEPOLIA_RPC_URL)"; exit 1; fi
	forge test \
		--fork-url $(FORK_URL) \
		$(if $(FORK_BLOCK),--fork-block-number $(FORK_BLOCK),) \
		-vv

cov  :; forge coverage --report lcov
gas  :; forge snapshot

# ------------------------------------------------------------------
# Local nodes
# ------------------------------------------------------------------
anvil :; anvil -m 'test test test test test test test test test test test junk' --steps-tracing --block-time 1

anvil-fork:
	@if [ -z "$(FORK_URL)" ]; then echo "Missing FORK_URL (or SEPOLIA_RPC_URL)"; exit 1; fi
	anvil --fork-url $(FORK_URL) $(if $(FORK_BLOCK),--fork-block-number $(FORK_BLOCK),) --steps-tracing --block-time 1

# ------------------------------------------------------------------
# Network args
#   - default: local anvil at :8545 using DEFAULT_ANVIL_KEY
#   - sepolia: use env vars from .env (SEPOLIA_RPC_URL, PRIVATE_KEY, ETHERSCAN_API_KEY)
# ------------------------------------------------------------------
NETWORK_ARGS := --rpc-url http://localhost:8545 --private-key $(DEFAULT_ANVIL_KEY) --broadcast

ifeq ($(findstring --network sepolia,$(ARGS)),--network sepolia)
	NETWORK_ARGS := --rpc-url $(SEPOLIA_RPC_URL) --private-key $(PRIVATE_KEY) --broadcast --verify --etherscan-api-key $(ETHERSCAN_API_KEY)  -vvvv
endif

# ------------------------------------------------------------------
# Deploy scripts (adjust names if your script files differ)
# ------------------------------------------------------------------

deployFaucet:
	@forge script script/DeployFaucet.s.sol:DeployFaucet $(NETWORK_ARGS)

deployRaffle:
	@forge script script/DeployRaffle.s.sol:DeployRaffle $(NETWORK_ARGS)

deployJacket:
	@forge script script/DeployDripJacket.s.sol:DeployDripJacket $(NETWORK_ARGS)

deployAll:
	@forge script script/DeployAll.s.sol:DeployAll $(NETWORK_ARGS)




