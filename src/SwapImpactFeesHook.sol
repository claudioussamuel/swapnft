// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;



import {BaseHook} from "v4-hooks-public/src/base/BaseHook.sol";
import {IPoolManager} from "v4-core/interfaces/IPoolManager.sol";
import {Hooks} from "v4-core/libraries/Hooks.sol";
import {PoolKey} from "v4-core/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "v4-core/types/PoolId.sol";
import {BalanceDelta} from "v4-core/types/BalanceDelta.sol";
import {LPFeeLibrary} from "v4-core/libraries/LPFeeLibrary.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "v4-core/types/BeforeSwapDelta.sol";
import {SwapParams} from "v4-core/types/PoolOperation.sol";
import {FullMath} from "v4-core/libraries/FullMath.sol";
import {TickMath} from "v4-core/libraries/TickMath.sol";
import {StateLibrary} from "v4-core/libraries/StateLibrary.sol";
import {SwapImpactNFT} from "./SwapImpactNFT.sol";

/**
 * @title  SwapImpactFeesHook
 * @author security-focused Uniswap v4 hook
 *
 * ┌──────────────────────────────────────────────────────────────────────────┐
 * │  SYSTEM OVERVIEW                                                         │
 * │                                                                          │
 * │  On every swap this hook does TWO things:                                │
 * │                                                                          │
 * │  1. BEFORE the swap  — check if swapper holds an impact NFT.            │
 * │     If yes, apply the tier discount to the dynamic LP fee and burn       │
 * │     the NFT (one-time-use coupon).                                       │
 * │                                                                          │
 * │  2. AFTER the swap   — measure the real sqrt-price shift, classify it   │
 * │     into a tier, and mint a fresh impact NFT to the swapper for their   │
 * │     *next* swap.                                                         │
 * │                                                                          │
 * │  Tier table (price impact = |ΔsqrtPrice| / sqrtPriceBefore)             │
 * │  ─────────────────────────────────────────────────────────────           │
 * │  Tier 1 – Featherweight   0.00 – 0.10 %   → 20 % fee discount          │
 * │  Tier 2 – Lightweight     0.10 – 0.50 %   → 40 % fee discount          │
 * │  Tier 3 – Middleweight    0.50 – 1.00 %   → 60 % fee discount          │
 * │  Tier 4 – Heavyweight     1.00 – 2.00 %   → 75 % fee discount          │
 * │  Tier 5 – Champion        2.00 %+         → 90 % fee discount          │
 * │                                                                          │
 * │  Fee override formula:                                                   │
 * │    appliedFee = BASE_FEE * (100 - discountPct) / 100                    │
 * │                                                                          │
 * │  Security properties:                                                    │
 * │  • NFT is soulbound (no transfers) → discount non-transferable          │
 * │  • NFT is burned before fee override → no re-use                        │
 * │  • sqrtPrice snapshot is captured atomically in beforeSwap context      │
 * │  • Only pools with DYNAMIC_FEE_FLAG can initialise this hook            │
 * └──────────────────────────────────────────────────────────────────────────┘
 */
contract SwapImpactFeesHook is BaseHook {
    using LPFeeLibrary for uint24;
    using PoolIdLibrary for PoolKey;
    using StateLibrary for IPoolManager;

    // ── Constants ────────────────────────────────────────────────────────────

    /// @notice Base LP fee: 0.30 % (in pips, 1 pip = 0.0001 %)
    uint24 public constant BASE_FEE = 3000;

    // Impact thresholds expressed as parts-per-million of sqrtPriceX96
    // We compare sqrtPrice ratios to avoid sqrt/division in the critical path.
    //
    //  0.10 % price impact  ≈ 0.050 % sqrtPrice shift  → 500  ppm
    //  0.50 % price impact  ≈ 0.250 % sqrtPrice shift  → 2500 ppm
    //  1.00 % price impact  ≈ 0.499 % sqrtPrice shift  → 4990 ppm
    //  2.00 % price impact  ≈ 0.995 % sqrtPrice shift  → 9950 ppm
    //
    // (sqrt(1 + x) - 1 ≈ x/2 for small x, so sqrtPricePpm ≈ pricePpm / 2)
    uint256 private constant SQRT_PPM_TIER1 = 500;   // < 0.10 % price impact
    uint256 private constant SQRT_PPM_TIER2 = 2500;  // < 0.50 % price impact
    uint256 private constant SQRT_PPM_TIER3 = 4990;  // < 1.00 % price impact
    uint256 private constant SQRT_PPM_TIER4 = 9950;  // < 2.00 % price impact
    // anything above TIER4 → TIER5

    // Discount percentages per tier (out of 100)
    uint24 private constant DISCOUNT_TIER1 = 20; // 20 % off
    uint24 private constant DISCOUNT_TIER2 = 40; // 40 % off
    uint24 private constant DISCOUNT_TIER3 = 60; // 60 % off
    uint24 private constant DISCOUNT_TIER4 = 75; // 75 % off
    uint24 private constant DISCOUNT_TIER5 = 90; // 90 % off

    // ── Storage ──────────────────────────────────────────────────────────────

    /// @notice The NFT contract this hook controls
    SwapImpactNFT public immutable nft;

    /**
     * @notice sqrtPriceX96 snapshot taken at the start of each swap.
     *
     *  Key = keccak256(poolId, swapper address)
     *  This avoids cross-pool or cross-user collisions and is cleaned up
     *  after every swap (afterSwap deletes it).
     *
     *  Storage slot chosen over transient storage for maximum compatibility
     *  across EVM versions.  A transient-storage version is trivial to add.
     */
    mapping(bytes32 => uint160) private _sqrtPriceSnapshot;

    // ── Errors ───────────────────────────────────────────────────────────────
    error MustUseDynamicFee();

    // ── Events ───────────────────────────────────────────────────────────────
    event FeeDiscountApplied(
        address indexed swapper,
        uint8 tier,
        uint24 fee,
        PoolId indexed poolId
    );
    event ImpactNFTAwarded(
        address indexed swapper,
        uint8 tier,
        uint256 sqrtPricePpm,
        PoolId indexed poolId
    );

    // ── Constructor ──────────────────────────────────────────────────────────
    constructor(IPoolManager _poolManager, SwapImpactNFT _nft) BaseHook(_poolManager) {
        nft = _nft;
    }

    // ── Hook permissions ─────────────────────────────────────────────────────
    function getHookPermissions()
        public
        pure
        override
        returns (Hooks.Permissions memory)
    {
        return Hooks.Permissions({
            beforeInitialize:              true,
            afterInitialize:               false,
            beforeAddLiquidity:            false,
            beforeRemoveLiquidity:         false,
            afterAddLiquidity:             false,
            afterRemoveLiquidity:          false,
            beforeSwap:                    true,
            afterSwap:                     true,
            beforeDonate:                  false,
            afterDonate:                   false,
            beforeSwapReturnDelta:         false,
            afterSwapReturnDelta:          false,
            afterAddLiquidityReturnDelta:  false,
            afterRemoveLiquidityReturnDelta: false
        });
    }

    // ── beforeInitialize ─────────────────────────────────────────────────────

    /// @dev Reject pools that don't use a dynamic fee — the hook needs to
    ///      override the fee per-swap.
    function _beforeInitialize(
        address,
        PoolKey calldata key,
        uint160
    ) internal pure override returns (bytes4) {
        if (!key.fee.isDynamicFee()) revert MustUseDynamicFee();
        return this.beforeInitialize.selector;
    }

    // ── beforeSwap ───────────────────────────────────────────────────────────

    /**
     * @dev  1. Decode the real swapper from hookData (abi-encoded address).
     *          `sender` here is the router — the immediate caller of PoolManager,
     *          NOT the originating EOA. Callers must pass abi.encode(msg.sender)
     *          as hookData so we can attribute the NFT correctly.
     *       2. Snapshot the current sqrtPrice for later impact measurement.
     *       3. If swapper holds an impact NFT → burn it, apply discount.
     */
    function _beforeSwap(
        address,
        PoolKey calldata key,
        SwapParams calldata,
        bytes calldata hookData
    ) internal override returns (bytes4, BeforeSwapDelta, uint24) {
        PoolId poolId = key.toId();

        // ── Decode real swapper ───────────────────────────────────────────
        // Fall back to address(0) guard: if hookData is missing/malformed,
        // skip the NFT check and charge base fee (safe degradation).
        address swapper = hookData.length >= 32
            ? abi.decode(hookData, (address))
            : address(0);

        // ── Snapshot sqrtPrice ────────────────────────────────────────────
        (uint160 sqrtPriceX96,,,) = poolManager.getSlot0(poolId);
        if (swapper != address(0)) {
            _sqrtPriceSnapshot[_snapshotKey(poolId, swapper)] = sqrtPriceX96;
        }

        // ── Check for impact NFT and apply discount ───────────────────────
        uint24 fee = BASE_FEE;
        if (swapper != address(0)) {
            uint8 bestTier = nft.bestTierOf(swapper);
            if (bestTier > 0) {
                // Burn first — prevents any re-entrancy re-use of the same NFT
                nft.burnUserTier(swapper, bestTier);
                fee = _applyDiscount(BASE_FEE, bestTier);
                emit FeeDiscountApplied(swapper, bestTier, fee, poolId);
            }
        }

        uint24 feeWithFlag = fee | LPFeeLibrary.OVERRIDE_FEE_FLAG;
        return (this.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, feeWithFlag);
    }

    // ── afterSwap ────────────────────────────────────────────────────────────

    /**
     * @dev  1. Decode the real swapper from hookData (same abi.encode(msg.sender) convention).
     *       2. Compute sqrtPrice shift vs. snapshot.
     *       3. Map to impact tier.
     *       4. Mint impact NFT to swapper (for use on their NEXT swap).
     *       5. Clean up snapshot slot.
     */
    function _afterSwap(
        address,
        PoolKey calldata key,
        SwapParams calldata,
        BalanceDelta,
        bytes calldata hookData
    ) internal override returns (bytes4, int128) {
        // Decode real swapper — same convention as _beforeSwap
        if (hookData.length < 32) return (this.afterSwap.selector, 0);
        address swapper = abi.decode(hookData, (address));
        if (swapper == address(0)) return (this.afterSwap.selector, 0);

        PoolId poolId = key.toId();
        bytes32 snapKey = _snapshotKey(poolId, swapper);

        uint160 sqrtPriceBefore = _sqrtPriceSnapshot[snapKey];
        delete _sqrtPriceSnapshot[snapKey];

        if (sqrtPriceBefore == 0) {
            return (this.afterSwap.selector, 0);
        }

        (uint160 sqrtPriceAfter,,,) = poolManager.getSlot0(poolId);

        // ── Compute |Δ| / before in ppm ──────────────────────────────────
        uint256 sqrtPricePpm = _sqrtPriceImpactPpm(sqrtPriceBefore, sqrtPriceAfter);

        // ── Classify tier ─────────────────────────────────────────────────
        uint8 tier = _classifyTier(sqrtPricePpm);

        // ── Mint impact NFT ───────────────────────────────────────────────
        try nft.mint(swapper, tier) {
            emit ImpactNFTAwarded(swapper, tier, sqrtPricePpm, poolId);
        } catch {
            // User already holds this tier — silently skip
        }

        return (this.afterSwap.selector, 0);
    }

    // ── Internal helpers ─────────────────────────────────────────────────────

    /// @dev Unique key per (pool, swapper) for the snapshot mapping.
    function _snapshotKey(PoolId poolId, address swapper)
        private
        pure
        returns (bytes32)
    {
        return keccak256(abi.encode(poolId, swapper));
    }

    /**
     * @dev Returns |sqrtPriceAfter - sqrtPriceBefore| / sqrtPriceBefore in ppm.
     *
     *  Uses FullMath.mulDiv to avoid phantom overflow on uint160 values.
     *  sqrtPriceX96 is a Q64.96 fixed-point number; division is exact in ratio.
     */
    function _sqrtPriceImpactPpm(uint160 before_, uint160 after_)
        private
        pure
        returns (uint256 ppm)
    {
        uint256 delta = before_ > after_
            ? uint256(before_) - uint256(after_)
            : uint256(after_) - uint256(before_);

        // ppm = delta * 1_000_000 / before_
        ppm = FullMath.mulDiv(delta, 1_000_000, uint256(before_));
    }

    /**
     * @dev Maps sqrtPrice impact (ppm) to a tier.
     *
     *  TIER boundaries (sqrtPrice ppm → approximate price impact):
     *    < 500   ppm  →  < 0.10 %  → Tier 1
     *    < 2500  ppm  →  < 0.50 %  → Tier 2
     *    < 4990  ppm  →  < 1.00 %  → Tier 3
     *    < 9950  ppm  →  < 2.00 %  → Tier 4
     *    ≥ 9950  ppm  →  ≥ 2.00 %  → Tier 5
     */
    function _classifyTier(uint256 sqrtPricePpm) private pure returns (uint8) {
        if (sqrtPricePpm < SQRT_PPM_TIER1) return 1;
        if (sqrtPricePpm < SQRT_PPM_TIER2) return 2;
        if (sqrtPricePpm < SQRT_PPM_TIER3) return 3;
        if (sqrtPricePpm < SQRT_PPM_TIER4) return 4;
        return 5;
    }

    /**
     * @dev Apply tier discount to base fee.
     *
     *  Discount is applied as: fee = BASE_FEE * (100 - discount%) / 100
     *  Result is floored to 1 pip to avoid a zero fee.
     */
    function _applyDiscount(uint24 baseFee, uint8 tier)
        private
        pure
        returns (uint24)
    {
        uint24 discountPct;
        if (tier == 1) discountPct = DISCOUNT_TIER1;
        else if (tier == 2) discountPct = DISCOUNT_TIER2;
        else if (tier == 3) discountPct = DISCOUNT_TIER3;
        else if (tier == 4) discountPct = DISCOUNT_TIER4;
        else discountPct = DISCOUNT_TIER5;

        uint24 discounted = (baseFee * (100 - discountPct)) / 100;
        return discounted < 1 ? 1 : discounted;
    }

    // ── View: tier info ───────────────────────────────────────────────────────

    /// @notice Returns the fee a swapper would be charged right now.
    function previewFee(address swapper) external view returns (uint24 fee, uint8 tier) {
        tier = nft.bestTierOf(swapper);
        fee = tier > 0 ? _applyDiscount(BASE_FEE, tier) : BASE_FEE;
    }

    /// @notice Human-readable tier name.
    function tierName(uint8 tier) external pure returns (string memory) {
        if (tier == 1) return "Featherweight";
        if (tier == 2) return "Lightweight";
        if (tier == 3) return "Middleweight";
        if (tier == 4) return "Heavyweight";
        if (tier == 5) return "Champion";
        return "None";
    }
}
