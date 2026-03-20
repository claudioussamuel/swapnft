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
    uint256 public constant UNICHAIN_CHAIN_ID = 130;
    uint256 public constant OPTIMISM_CHAIN_ID = 10;
    uint256 public constant BASE_CHAIN_ID = 8453;
    uint256 public constant UNICHAIN_SEPOLIA_CHAIN_ID = 1301;
    uint256 public constant BASE_SEPOLIA_CHAIN_ID = 84532;

    mapping(uint256 => NetworkConfig) public networkConfigs;

    constructor() {
        // Local default values (placeholders).
        networkConfigs[LOCAL_CHAIN_ID] = NetworkConfig({
            poolManager: IPoolManager(address(0)),
            admin: msg.sender
        });

        networkConfigs[SEPOLIA_CHAIN_ID] = NetworkConfig({
            poolManager: IPoolManager(0xE03A1074c86CFeDd5C142C4F04F1a1536e203543),
            admin: msg.sender
        });

        networkConfigs[ETH_MAINNET_CHAIN_ID] = NetworkConfig({
            poolManager: IPoolManager(0x000000000004444c5dc75cB358380D2e3dE08A90),
            admin: msg.sender
        });

        networkConfigs[UNICHAIN_CHAIN_ID] = NetworkConfig({
            poolManager: IPoolManager(0x1F98400000000000000000000000000000000004),
            admin: msg.sender
        });

        networkConfigs[OPTIMISM_CHAIN_ID] = NetworkConfig({
            poolManager: IPoolManager(0x9a13F98Cb987694C9F086b1F5eB990EeA8264Ec3),
            admin: msg.sender
        });

        networkConfigs[BASE_CHAIN_ID] = NetworkConfig({
            poolManager: IPoolManager(0x498581fF718922c3f8e6A244956aF099B2652b2b),
            admin: msg.sender
        });

        networkConfigs[UNICHAIN_SEPOLIA_CHAIN_ID] = NetworkConfig({
            poolManager: IPoolManager(0x00B036B58a818B1BC34d502D3fE730Db729e62AC),
            admin: msg.sender
        });

        networkConfigs[BASE_SEPOLIA_CHAIN_ID] = NetworkConfig({
            poolManager: IPoolManager(0x05E73354cFDd6745C338b50BcFDfA3Aa6fA03408),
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
