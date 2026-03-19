// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Test,console} from "forge-std/Test.sol";
import {Deployers} from "@uniswap/v4-core/test/utils/Deployers.sol";
import {LPFeeLibrary} from "v4-core/libraries/LPFeeLibrary.sol";
import {Hooks} from "v4-core/libraries/Hooks.sol";
import {PoolSwapTest} from "v4-core/test/PoolSwapTest.sol";
import {SwapImpactFeesHook} from "../src/SwapImpactFeesHook.sol";
import {SwapImpactNFT} from "../src/SwapImpactNFT.sol";
import {TickMath} from "v4-core/libraries/TickMath.sol";
import {SwapParams, ModifyLiquidityParams} from "v4-core/types/PoolOperation.sol";

contract TestSwapImpactFeesHook is Test, Deployers {
    SwapImpactFeesHook public hook;
    SwapImpactNFT public nft;

    function setUp() public {
        // Deploy v4-core and tokens
        deployFreshManagerAndRouters();
        deployMintAndApprove2Currencies();

        nft = new SwapImpactNFT();

        // Use synthetic hook address from flags for deterministic deployment
        address hookAddress = address(
            uint160(
                Hooks.BEFORE_INITIALIZE_FLAG |
                Hooks.BEFORE_SWAP_FLAG |
                Hooks.AFTER_SWAP_FLAG
            )
        );

        // Deploy hook bytecode to that address with encoded constructor args
        deployCodeTo("SwapImpactFeesHook.sol", abi.encode(manager, nft), hookAddress);
        hook = SwapImpactFeesHook(hookAddress);

        // Register hook address in NFT
        nft.setHook(hookAddress);

        (key, ) = initPool(
            currency0,
            currency1,
            hook,
            LPFeeLibrary.DYNAMIC_FEE_FLAG,
            SQRT_PRICE_1_1
        );

        modifyLiquidityRouter.modifyLiquidity(
            key,
            ModifyLiquidityParams({
                tickLower: -60,
                tickUpper: 60,
                liquidityDelta: 100 ether,
                salt: bytes32(0)
            }),
            ZERO_BYTES
        );
    }

    function test_swapAwardsNFTAndAppliesDiscount() public {
        PoolSwapTest.TestSettings memory settings = PoolSwapTest.TestSettings({
            takeClaims: false,
            settleUsingBurn: false
        });

        SwapParams memory params = SwapParams({
            zeroForOne: true,
            amountSpecified: -0.0001 ether,
            sqrtPriceLimitX96: TickMath.MIN_SQRT_PRICE + 1
        });

        bytes memory hookData = abi.encode(address(this));

        (uint24 fee0, uint8 tier0) = hook.previewFee(address(this));
        console.log("initial fee", fee0);
        console.log("initial tier", tier0);
        assertEq(fee0, 3000);
        assertEq(tier0, 0);

        // first swap: should award an NFT
        swapRouter.swap(key, params, settings, hookData);

        uint8 mintedTier = nft.bestTierOf(address(this));
        (uint24 fee1, uint8 tier1) = hook.previewFee(address(this));
        console.log("after first swap tier", mintedTier);
        console.log("after first swap preview fee", fee1);
        assertGt(mintedTier, 0);
        assertEq(tier1, mintedTier);
        assertLt(fee1, 3000);

        // second swap: should burn and then award again
        swapRouter.swap(key, params, settings, hookData);
        uint8 tier2 = nft.bestTierOf(address(this));
        (uint24 fee2, uint8 tier2Preview) = hook.previewFee(address(this));
        console.log("after second swap tier", tier2);
        console.log("after second swap fee", fee2);
        assertGt(tier2, 0);
        assertEq(tier2Preview, tier2);
    }

    function test_nft_duplicateTierRevert() public {
        // Mint one tier via hook address
        vm.prank(address(hook));
        nft.mint(address(this), 1);

        // Attempt to mint the same tier again should revert UserAlreadyHoldsTier
        vm.expectRevert(abi.encodeWithSelector(SwapImpactNFT.UserAlreadyHoldsTier.selector, address(this), uint8(1)));
        vm.prank(address(hook));
        nft.mint(address(this), 1);
    }

    function test_nft_burnAndReMintForTier() public {
        vm.prank(address(hook));
        nft.mint(address(this), 2);
        assertEq(nft.bestTierOf(address(this)), 2);

        vm.prank(address(hook));
        nft.burnUserTier(address(this), 2);
        assertEq(nft.bestTierOf(address(this)), 0);

        vm.prank(address(hook));
        nft.mint(address(this), 3);
        assertEq(nft.bestTierOf(address(this)), 3);
    }

    function test_previewFeeAndTierName() public {
        (uint24 fee, uint8 tier) = hook.previewFee(address(this));
        assertEq(fee, 3000);
        assertEq(tier, 0);
        assertEq(hook.tierName(1), "Featherweight");
        assertEq(hook.tierName(5), "Champion");
    }
}