// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title SwapImpactNFT
 * @notice Soulbound-style NFTs minted to swappers based on price impact tier.
 *         Only the hook contract can mint or burn these tokens.
 * @author Claudious Samuel Mensah Opoku
 *
 * Tiers:
 *   TIER_1 — Featherweight  : 0.00% – 0.10% impact  → 20% fee discount
 *   TIER_2 — Lightweight    : 0.10% – 0.50% impact  → 40% fee discount
 *   TIER_3 — Middleweight   : 0.50% – 1.00% impact  → 60% fee discount
 *   TIER_4 — Heavyweight    : 1.00% – 2.00% impact  → 75% fee discount
 *   TIER_5 — Champion       : 2.00%+       impact  → 90% fee discount
 */
contract SwapImpactNFT is ERC721, Ownable {
    // ── Tier identifiers ────────────────────────────────────────────────────
    uint8 public constant TIER_1 = 1; // Featherweight
    uint8 public constant TIER_2 = 2; // Lightweight
    uint8 public constant TIER_3 = 3; // Middleweight
    uint8 public constant TIER_4 = 4; // Heavyweight
    uint8 public constant TIER_5 = 5; // Champion

    // ── Storage ─────────────────────────────────────────────────────────────
    /// @notice Address of the hook contract — the only minter/burner
    address public hook;

    /// @notice Auto-incrementing token id counter
    uint256 private _nextTokenId;

    /// @notice Tier stored per token id
    mapping(uint256 => uint8) public tokenTier;

    /// @notice One NFT per wallet per tier (wallet → tier → tokenId, 0 = none)
    mapping(address => mapping(uint8 => uint256)) public userTierToken;

    // ── Events ───────────────────────────────────────────────────────────────
    event HookSet(address indexed hook);
    event ImpactNFTMinted(address indexed to, uint256 indexed tokenId, uint8 tier);
    event ImpactNFTBurned(uint256 indexed tokenId, uint8 tier);

    // ── Errors ───────────────────────────────────────────────────────────────
    error OnlyHook();
    error UserAlreadyHoldsTier(address user, uint8 tier);
    error TokenDoesNotExist(uint256 tokenId);

    // ── Modifiers ────────────────────────────────────────────────────────────
    modifier onlyHook() {
        if (msg.sender != hook) revert OnlyHook();
        _;
    }

    // ── Constructor ──────────────────────────────────────────────────────────
    constructor() ERC721("SwapImpact NFT", "SIMP") Ownable(msg.sender) {}

    // ── Admin ────────────────────────────────────────────────────────────────
    /// @notice Set the hook address. Can only be called once (or by owner to update).
    function setHook(address _hook) external onlyOwner {
        hook = _hook;
        emit HookSet(_hook);
    }

    // ── Hook-gated mint / burn ────────────────────────────────────────────────

    /**
     * @notice Mint an impact NFT to `to` for the given tier.
     *         If the user already holds that tier, skip (no revert) — the hook
     *         decides whether to award upgrades or stack; here we simply guard.
     */
    function mint(address to, uint8 tier) external onlyHook returns (uint256 tokenId) {
        // One NFT per tier per user — if they already have it, do nothing
        if (userTierToken[to][tier] != 0) revert UserAlreadyHoldsTier(to, tier);

        _nextTokenId++;
        tokenId = _nextTokenId;

        tokenTier[tokenId] = tier;
        userTierToken[to][tier] = tokenId;

        _mint(to, tokenId);
        emit ImpactNFTMinted(to, tokenId, tier);
    }

    /**
     * @notice Burn the impact NFT held by `user` for `tier`.
     *         Called by the hook after the fee discount is applied.
     */
    function burnUserTier(address user, uint8 tier) external onlyHook {
        uint256 tokenId = userTierToken[user][tier];
        if (tokenId == 0) revert TokenDoesNotExist(tokenId);

        delete userTierToken[user][tier];
        delete tokenTier[tokenId];

        _burn(tokenId);
        emit ImpactNFTBurned(tokenId, tier);
    }

    // ── View helpers ──────────────────────────────────────────────────────────

    /// @notice Returns the best (highest) tier NFT a user currently holds, 0 if none.
    function bestTierOf(address user) external view returns (uint8 best) {
        for (uint8 t = TIER_5; t >= TIER_1; t--) {
            if (userTierToken[user][t] != 0) return t;
        }
        return 0;
    }

    /// @notice Returns true if `user` holds a token for `tier`.
    function holdsTier(address user, uint8 tier) external view returns (bool) {
        return userTierToken[user][tier] != 0;
    }

    // ── Prevent transfers (soulbound behaviour) ───────────────────────────────
    function _update(
        address to,
        uint256 tokenId,
        address auth
    ) internal override returns (address) {
        address from = _ownerOf(tokenId);
        // Allow mint (from == address(0)) and burn (to == address(0))
        if (from != address(0) && to != address(0)) {
            revert("SwapImpactNFT: soulbound - transfers disabled");
        }
        return super._update(to, tokenId, auth);
    }
}
