// SPDX-License-Identifier: GPL-3.0-or-later
pragma solidity ^0.8.24;

import {PkIotaRegistry} from "../src/PkIotaRegistry.sol";

interface VmScript {
    function startBroadcast() external;
    function stopBroadcast() external;
}

/// forge script script/Deploy.s.sol:Deploy --rpc-url $EVM_RPC_URL \
///   --private-key $EVM_ADMIN_KEY --broadcast
/// The deployer becomes the registry owner (the Pk-IOTA administrator).
contract Deploy {
    VmScript constant vm = VmScript(address(uint160(uint256(keccak256("hevm cheat code")))));

    function run() external returns (PkIotaRegistry reg) {
        vm.startBroadcast();
        reg = new PkIotaRegistry();
        vm.stopBroadcast();
    }
}
