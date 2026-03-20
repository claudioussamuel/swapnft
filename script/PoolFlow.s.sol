// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.19;

import {Script, console2} from "forge-std/Script.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {IPoolManager} from "v4-core/interfaces/IPoolManager.sol";
import {IUnlockCallback} from "v4-core/interfaces/callback/IUnlockCallback.sol";
import {IHooks} from "v4-core/interfaces/IHooks.sol";
import {PoolKey} from "v4-core/types/PoolKey.sol";
import {Currency} from "v4-core/types/Currency.sol";
import {ModifyLiquidityParams, SwapParams} from "v4-core/types/PoolOperation.sol";
import {BalanceDelta} from "v4-core/types/BalanceDelta.sol";
import {LPFeeLibrary} from "v4-core/libraries/LPFeeLibrary.sol";
import {TickMath} from "v4-core/libraries/TickMath.sol";
import {SwapImpactNFT} from "../src/SwapImpactNFT.sol";
import {SwapImpactFeesHook} from "../src/SwapImpactFeesHook.sol";
import {HelperConfig} from "./HelperConfig.s.sol";

contract SimpleERC20 is ERC20 {
    constructor(string memory name_, string memory symbol_) ERC20(name_, symbol_) {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

contract PoolFlow is Script, IUnlockCallback {
    enum FlowAction {
        None,
        AddLiquidity,
        Swap
    }

    IPoolManager public poolManager;
    PoolKey public key;
    SimpleERC20 public tokenA;
    SimpleERC20 public tokenB;
    SwapImpactNFT public nft;
    SwapImpactFeesHook public hook;
    FlowAction public action;

    function run() external returns (address, address) {
        HelperConfig helperConfig = new HelperConfig();
        HelperConfig.NetworkConfig memory cfg = helperConfig.getConfig();
        poolManager = cfg.poolManager;

        require(address(poolManager) != address(0), "PoolFlow: poolManager is zero");

        vm.startBroadcast();

        tokenA = new SimpleERC20("PoolFlow Token A", "PFTA");
        tokenB = new SimpleERC20("PoolFlow Token B", "PFTB");

        // Deploy the NFT and hook for this pool and set hook in NFT.
        nft = new SwapImpactNFT();
        hook = new SwapImpactFeesHook(poolManager, nft);
        nft.setHook(address(hook));

        // A pool key requires sorted currencies; ensure currency0 < currency1.
        (Currency currency0, Currency currency1) = _sortCurrencies(address(tokenA), address(tokenB));

        key = PoolKey({
            currency0: currency0,
            currency1: currency1,
            fee: LPFeeLibrary.DYNAMIC_FEE_FLAG,
            tickSpacing: 60,
            hooks: IHooks(address(hook))
        });

        // Initialize at 1:1 price (sqrtPriceX96 = 2^96)
        poolManager.initialize(key, uint160(1 << 96));
        console2.log("Pool created initialized.");

        // Mint token balances for this script contract
        tokenA.mint(address(this), 1e24);
        tokenB.mint(address(this), 1e24);

        action = FlowAction.AddLiquidity;
        poolManager.unlock(abi.encode(0));
        console2.log("Liquidity added.");

        action = FlowAction.Swap;
        poolManager.unlock(abi.encode(0));
        console2.log("Swap complete.");

        vm.stopBroadcast();

        return (address(tokenA), address(tokenB));
    }

    function unlockCallback(bytes calldata) external returns (bytes memory) {
        if (action == FlowAction.AddLiquidity) {
            ModifyLiquidityParams memory params = ModifyLiquidityParams({
                tickLower: -1200,
                tickUpper: 1200,
                liquidityDelta: 1e18,
                salt: bytes32(0)
            });

            (int256 d,) = poolManager.modifyLiquidity({
                key: key,
                params: params,
                hookData: ""
            });

            BalanceDelta delta = BalanceDelta.wrap(d);
            if (delta.amount0() < 0) {
                uint256 amount0 = uint128(-delta.amount0());
                tokenA.transfer(address(poolManager), amount0);
                poolManager.sync(key.currency0);
            }
            if (delta.amount1() < 0) {
                uint256 amount1 = uint128(-delta.amount1());
                tokenB.transfer(address(poolManager), amount1);
                poolManager.sync(key.currency1);
            }
            poolManager.settle();

            return "";
        } else if (action == FlowAction.Swap) {
            // Swap tokenA for tokenB as exact input using amount from balance
            uint256 amountIn = 1e20;
            // send tokenA to manager
            tokenA.transfer(address(poolManager), amountIn);
            poolManager.sync(key.currency0);

            int256 d = poolManager.swap({
                key: key,
                params: SwapParams({
                    zeroForOne: true,
                    amountSpecified: -(int256(amountIn)),
                    sqrtPriceLimitX96: TickMath.MIN_SQRT_PRICE + 1
                }),
                hookData: abi.encode(address(this))
            });

            BalanceDelta delta = BalanceDelta.wrap(d);
            int128 amount0 = delta.amount0();
            int128 amount1 = delta.amount1();

            // settle outgoing token0
            if (amount0 < 0) {
                poolManager.settle();
            }

            // withdraw received token1
            if (amount1 > 0) {
                poolManager.take(key.currency1, address(this), uint256(amount1));
            }

            return "";
        }

        return "";
    }

    function _sortCurrencies(address a, address b) internal pure returns (Currency, Currency) {
        if (a < b) {
            return (Currency.wrap(a), Currency.wrap(b));
        }
        return (Currency.wrap(b), Currency.wrap(a));
    }
}
