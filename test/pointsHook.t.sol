// SPDX-License-Identifier:MIT
pragma solidity 0.8.26;

import "forge-std/console.sol";
import {Test} from "forge-std/Test.sol";

import {Deployers} from "@uniswap/v4-core/test/utils/Deployers.sol";
import {PoolSwapTest} from "v4-core/test/PoolSwapTest.sol";
import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";
import {PoolManager} from "v4-core/PoolManager.sol";
import {SwapParams, ModifyLiquidityParams} from "v4-core/types/PoolOperation.sol";
import {IPoolManager} from "v4-core/interfaces/IPoolManager.sol";
import {Currency} from "v4-core/types/Currency.sol";
import {PoolKey} from "v4-core/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "v4-core/types/PoolId.sol";
import {BalanceDelta} from "v4-core/types/BalanceDelta.sol";

import {Hooks} from "v4-core/libraries/Hooks.sol";
import {TickMath} from "v4-core/libraries/TickMath.sol";
import {SqrtPriceMath} from "v4-core/libraries/SqrtPriceMath.sol";
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";
import {ERC1155TokenReceiver} from "solmate/src/tokens/ERC1155.sol";
import {PointsHook} from "../src/PointsHook.sol";

contract TestPointHook is Test, Deployers, ERC1155TokenReceiver {
    MockERC20 token;
    Currency ethCurrency = Currency.wrap(address(0));
    Currency tokenCurrency;
    PointsHook hook;

    function setUp() public {
        // Deploy PoolManager and Router Contracts
        deployFreshManagerAndRouters();

        // Deploy our Token Contract
        token = new MockERC20("Test Token", "TEST", 18);
        tokenCurrency = Currency.wrap(address(token));

        // Mint a bunch of TOKEN to ourselves and to address(1)

        token.mint(address(this), type(uint128).max);
        token.mint(address(1), type(uint128).max);

        // Deploy hook to an address that has the proper flag set
        uint160 flags = uint160(Hooks.AFTER_SWAP_FLAG);
        deployCodeTo("PointsHook.sol", abi.encode(manager), address(flags));

        // Deploy our hook
        hook = PointsHook(address(flags));

        // Approve our TOKEN for spending on the swap  router and modify liquidity router
        token.approve(address(swapRouter), type(uint256).max);
        token.approve(address(modifyLiquidityRouter), type(uint256).max);

        // Initialise a ETH=>TOKEN pool
        (key, ) = initPool(
            ethCurrency, // Currency 0 = ETH
            tokenCurrency, // Currency 1 = TOKEN
            hook, // Hook Contract
            3000, // Swap fee
            SQRT_PRICE_1_1 // Initial Sqrt(Price) value = 1
        );
        // Provide initial liquidity
        uint160 sqrtPriceAtTickLower = TickMath.getSqrtPriceAtTick(-60);
        uint160 sqrtPriceAtTickUpper = TickMath.getSqrtPriceAtTick(60);

        uint256 ethToAdd = 0.003 ether; // 0.003 ETH
        uint128 liquidityDelta = LiquidityAmounts.getLiquidityForAmount0(
            SQRT_PRICE_1_1,
            sqrtPriceAtTickUpper,
            ethToAdd
        );
        uint256 tokenToAdd = LiquidityAmounts.getAmount1ForLiquidity(
            sqrtPriceAtTickLower,
            SQRT_PRICE_1_1,
            liquidityDelta
        );
        modifyLiquidityRouter.modifyLiquidity{value: ethToAdd}(
            key,
            ModifyLiquidityParams({
                tickLower: -60,
                tickUpper: 60,
                liquidityDelta: int256(uint256(liquidityDelta)),
                salt: bytes32(0)
            }),
            ZERO_BYTES
        );
    }
    // basic unit test for swap functionality
    // We neeed to test that after a swap, the correct amount of points are minted to the user
    function test_swap() public {
        //Get poolId and original point balance
        uint256 poolIdUint = uint256(PoolId.unwrap(key.toId()));
        uint256 pointBalanceOriginal = hook.balanceOf(
            address(this),
            poolIdUint
        );
        assertEq(
            pointBalanceOriginal,
            0,
            "Initial point balance should be zero"
        );
        //set user address in hook Data
        bytes memory hookData = abi.encode(address(this));

        // Perform a swap: Swap 0.001 ETH for TOKEN
        // We should get 20% of the actual ETH spent in points
        BalanceDelta delta = swapRouter.swap{value: 0.001 ether}(
            key,
            SwapParams({
                zeroForOne: true,
                amountSpecified: -int256(0.001 ether),
                sqrtPriceLimitX96: TickMath.MIN_SQRT_PRICE + 1
            }),
            PoolSwapTest.TestSettings({
                takeClaims: false,
                settleUsingBurn: false
            }),
            hookData
        );

        // Verify points were minted based on actual ETH spent
        uint256 pointBalanceAfter = hook.balanceOf(address(this), poolIdUint);
        // uint256 ethSpent = uint256(int256(-delta.amount0()));
        uint256 expectedPoints = 0.001 ether / 5; // 20% of actual ETH spent
        assertEq(
            pointBalanceAfter - pointBalanceOriginal,
            expectedPoints,
            "Points should be 20% of ETH spent"
        );
    }
    function test_swap_tokenForEth() public {
        // Get poolId and original point balance
        uint256 poolIdUint = uint256(PoolId.unwrap(key.toId()));
        uint256 pointBalanceOriginal = hook.balanceOf(
            address(this),
            poolIdUint
        );
        assertEq(
            pointBalanceOriginal,
            0,
            "Initial point balance should be zero"
        );
        //set user address in hook Data
        bytes memory hookData = abi.encode(address(this));

        // Perform a swap: Swap TOKEN for 0.001 ETH
        // We should get 0 points minted since we are swapping TOKEN for ETH
        // token.mint(address(this), 1 ether); // Mint some TOKEN to ourselves

        BalanceDelta delta = swapRouter.swap(
            key,
            SwapParams({
                zeroForOne: false,
                amountSpecified: int256(1 ether),
                sqrtPriceLimitX96: TickMath.MAX_SQRT_PRICE - 1
            }),
            PoolSwapTest.TestSettings({
                takeClaims: false,
                settleUsingBurn: false
            }),
            hookData
        );

        // Verify no points were minted
        uint256 pointBalanceAfter = hook.balanceOf(address(this), poolIdUint);
        assertEq(
            pointBalanceAfter,
            pointBalanceOriginal,
            "No points should be minted when swapping TOKEN for ETH"
        );
    }
    function testFuzz_swap(
        uint256 _amount,
        bool _zeroForOne,
        address _pointsRecipient
    ) public {
        //To ensure that we can convert the uint to an int, we need to ensure that the amount is less than int128 max
        // vm.assume(_amount < type(uint128).max);
        _amount = bound(_amount, 5, type(uint128).max); //bound amount between 5 and 10 ether

        // Ensure that we have enough tokens to fill the swap
        if (_zeroForOne) {
            // We need more ETH
            deal(address(this), _amount);
        } else {
            // We need more TOKEN
            deal(address(token), address(this), _amount);
            token.approve(address(swapRouter), _amount);
        }

        //Get poolId and original point balance
        uint256 poolIdUint = uint256(PoolId.unwrap(key.toId()));
        uint256 pointsBalanceOriginal = hook.balanceOf(
            _pointsRecipient,
            poolIdUint
        );

        // Set user address in hook data
        bytes memory hookData = abi.encode(_pointsRecipient);

        swapRouter.swap{value: _zeroForOne ? _amount : 0}(
            key,
            SwapParams({
                zeroForOne: _zeroForOne,
                amountSpecified: -int256(_amount), // Exact input for output swap
                sqrtPriceLimitX96: _zeroForOne
                    ? TickMath.MIN_SQRT_PRICE + 1
                    : TickMath.MAX_SQRT_PRICE - 1
            }),
            PoolSwapTest.TestSettings({
                takeClaims: false,
                settleUsingBurn: false
            }),
            hookData
        );

        uint256 pointsBalanceAfterSwap = hook.balanceOf(
            _pointsRecipient,
            poolIdUint
        );

        // @todo We only gain points if the are swapping ETH for TOKEN
        if (_zeroForOne) {
            assertGt(
                pointsBalanceAfterSwap,
                pointsBalanceOriginal,
                "No points gained"
            );
        } else {
            assertEq(
                pointsBalanceAfterSwap,
                pointsBalanceOriginal,
                "Points balance is not correct"
            );
        }
    }
}
