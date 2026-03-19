// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.19;

import {Script} from "forge-std/Script.sol";
import {IPoolManager} from "v4-core/interfaces/IPoolManager.sol";

contract HelperConfig is Script {
    struct NetworkConfig {
        IPoolManager poolManager;
        address admin;
    }

    uint256 public constant LOCAL_CHAIN_ID = 31337;
    uint256 public constant SEPOLIA_CHAIN_ID = 11155111;
    uint256 public constant ETH_MAINNET_CHAIN_ID = 1;

    mapping(uint256 => NetworkConfig) public networkConfigs;

    constructor() {
        // Local default values (placeholders).
        networkConfigs[LOCAL_CHAIN_ID] = NetworkConfig({
            poolManager: IPoolManager(address(0)),
            admin: msg.sender
        });

        // Example Sepolia values—replace with real addresses
        networkConfigs[SEPOLIA_CHAIN_ID] = NetworkConfig({
            poolManager: IPoolManager(address(0)),
            admin: msg.sender
        });

        networkConfigs[ETH_MAINNET_CHAIN_ID] = NetworkConfig({
            poolManager: IPoolManager(address(0)),
            admin: msg.sender
        });
    }

    function getConfig() public view returns (NetworkConfig memory) {
        NetworkConfig memory cfg = networkConfigs[block.chainid];
        require(address(cfg.admin) != address(0), "HelperConfig: no config for chain");
        return cfg;
    }

    function setConfig(uint256 chainId, NetworkConfig memory cfg) public {
        networkConfigs[chainId] = cfg;
    }
}
