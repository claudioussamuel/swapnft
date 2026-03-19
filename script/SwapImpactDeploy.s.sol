// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.19;

import {Script, console2} from "forge-std/Script.sol";
import {SwapImpactNFT} from "../src/SwapImpactNFT.sol";
import {SwapImpactFeesHook} from "../src/SwapImpactFeesHook.sol";
import {HelperConfig} from "./HelperConfig.s.sol";
import {IPoolManager} from "v4-core/interfaces/IPoolManager.sol";
import {Hooks} from "v4-core/libraries/Hooks.sol";
import {HookMiner} from "v4-hooks-public/src/utils/HookMiner.sol";

contract SwapImpactDeploy is Script {
    // For deterministic hook addresses, use the Known CREATE2 deployer
    address internal constant CREATE2_DEPLOYER = 0x4e59b44847b379578588920cA78FbF26c0B4956C;

    function run() external returns (SwapImpactNFT, SwapImpactFeesHook, HelperConfig) {
        HelperConfig helperConfig = new HelperConfig();
        HelperConfig.NetworkConfig memory cfg = helperConfig.getConfig();

        vm.startBroadcast();

        SwapImpactNFT nft = new SwapImpactNFT();
        SwapImpactFeesHook hook = SwapImpactFeesHook(address(0));

        if (address(cfg.poolManager) == address(0)) {
            console2.log("WARNING: poolManager is zero address in helper config");
        } else {
            // use flags for beforeInitialize, beforeSwap and afterSwap permissions
            uint160 flags = uint160(Hooks.BEFORE_INITIALIZE_FLAG | Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG);
            bytes memory constructorArgs = abi.encode(IPoolManager(address(cfg.poolManager)), nft);
            (address hookAddress, bytes32 salt) = HookMiner.find(CREATE2_DEPLOYER, flags, type(SwapImpactFeesHook).creationCode, constructorArgs);

            hook = new SwapImpactFeesHook{salt: salt}(IPoolManager(address(cfg.poolManager)), nft);
            require(address(hook) == hookAddress, "SwapImpactDeploy: hook address mismatch");
            nft.setHook(address(hook));
        }

        vm.stopBroadcast();

        console2.log("SwapImpactNFT deployed:", address(nft));
        console2.log("SwapImpactFeesHook deployed:", address(hook));
        return (nft, hook, helperConfig);
    }
}
