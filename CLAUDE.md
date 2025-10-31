# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is a Uniswap v4 Hook development project using Foundry. The repository is set up for developing custom hooks that integrate with Uniswap v4's PoolManager architecture. Hooks allow developers to execute custom logic at key lifecycle points in pool operations.

## Build System

This project uses Foundry with the following configuration:
- Solidity version: 0.8.26
- EVM version: Cancun
- Source directory: `src/`
- Test directory: `test/`
- Script directory: `script/`
- Library directory: `lib/`

### Essential Commands

**Build:**
```bash
forge build
```

**Test:**
```bash
forge test              # Run all tests
forge test -vvv         # Run with verbose output (3 levels)
forge test --match-test test_Increment  # Run specific test
forge test --match-contract CounterTest # Run specific contract tests
```

**Format:**
```bash
forge fmt               # Format all files
forge fmt --check       # Check formatting without modifying
```

**Gas Analysis:**
```bash
forge snapshot          # Generate gas snapshots
forge test --gas-report # Show gas usage in tests
```

**Local Development:**
```bash
anvil                   # Start local Ethereum node
```

**Deploy:**
```bash
forge script script/Counter.s.sol:CounterScript --rpc-url <rpc_url> --private-key <private_key>
```

## Architecture

### Dependencies

The project includes two major dependencies via git submodules:
- **v4-periphery**: Uniswap v4 periphery contracts providing routers, position managers, and base implementations
- **forge-std**: Foundry's standard library for testing and scripting

### Import Remappings

The project uses extensive remappings (see `remappings.txt`) to simplify imports:
- `v4-core/`: Core Uniswap v4 contracts (PoolManager, Pool, etc.)
- `v4-periphery/`: Periphery contracts (routers, position managers)
- `forge-std/`: Foundry standard library
- `@uniswap/v4-core/`: Alternative path to v4-core
- `@openzeppelin/`: OpenZeppelin contracts
- `permit2/`: Permit2 integration
- `solmate/`: Gas-optimized contracts

### Project Structure

```
src/          # Hook implementations and main contracts
test/         # Foundry tests (*.t.sol files)
script/       # Deployment and interaction scripts (*.s.sol files)
lib/          # External dependencies (git submodules)
```

### Hook Development Pattern

When developing Uniswap v4 hooks:
1. Hooks inherit from base contracts in `v4-periphery/src/base/`
2. The `BaseHook` or specialized bases like `BaseTokenWrapperHook` provide scaffolding
3. Hooks must implement specific callback functions (beforeSwap, afterSwap, etc.)
4. Hook addresses have special requirements due to flag-based permissions
5. Use `SafeCallback` to ensure only PoolManager can call hooks
6. Consider using `ImmutableState` for efficient PoolManager reference

### Testing Pattern

Tests follow the Foundry pattern:
- Inherit from `forge-std/Test.sol`
- Use `setUp()` for test initialization
- Prefix test functions with `test_` or `testFuzz_` for fuzzing
- Use assertions: `assertEq`, `assertTrue`, `assertLt`, etc.
- Use `vm` cheatcodes for advanced testing (vm.prank, vm.expectRevert, etc.)

## CI/CD

The project uses GitHub Actions (`.github/workflows/test.yml`) with the `FOUNDRY_PROFILE=ci` environment variable. The CI pipeline:
1. Checks code formatting with `forge fmt --check`
2. Builds contracts with size reporting: `forge build --sizes`
3. Runs tests with verbose output: `forge test -vvv`
