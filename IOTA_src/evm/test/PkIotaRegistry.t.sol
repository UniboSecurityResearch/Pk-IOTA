// SPDX-License-Identifier: GPL-3.0-or-later
pragma solidity ^0.8.24;

import {PkIotaRegistry} from "../src/PkIotaRegistry.sol";

/// Minimal subset of the Foundry cheatcode interface (no forge-std needed).
interface Vm {
    struct Log {
        bytes32[] topics;
        bytes data;
        address emitter;
    }

    function prank(address) external;
    function warp(uint256) external;
    function expectRevert(bytes4) external;
    function expectEmit(bool, bool, bool, bool, address) external;
    function recordLogs() external;
    function getRecordedLogs() external returns (Log[] memory);
}

contract PkIotaRegistryTest {
    Vm constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));

    // ds-test style log events: printed by `forge test -vv`
    event log_named_uint(string key, uint256 val);

    event CertIssued(bytes32 indexed id, bytes der, uint64 notAfter);
    event CertRevoked(bytes32 indexed id);

    PkIotaRegistry reg;
    address constant STRANGER = address(0xBEEF);
    address constant NEW_ADMIN = address(0xA11CE);
    uint64 constant FAR = 4102444800; // 2100-01-01

    function setUp() public {
        vm.warp(1_800_000_000);
        reg = new PkIotaRegistry();
    }

    function der(uint256 seed, uint256 len) internal pure returns (bytes memory b) {
        b = new bytes(len);
        bytes32 h = keccak256(abi.encode(seed));
        for (uint256 i = 0; i < len; i++) {
            if (i % 32 == 0) h = keccak256(abi.encode(h, i));
            b[i] = h[i % 32];
        }
    }

    function assertEq(uint256 a, uint256 b, string memory what) internal pure {
        require(a == b, what);
    }

    // ------------------------------------------------------------------

    function test_OwnerIsDeployer() public view {
        require(reg.owner() == address(this), "owner");
        require(reg.pendingOwner() == address(0), "pending");
    }

    function test_IssueStoresAndEmits() public {
        bytes memory d = der(1, 900);
        bytes32 id = sha256(d);
        vm.expectEmit(true, false, false, true, address(reg));
        emit CertIssued(id, d, FAR);
        reg.issue(d, FAR);

        (bytes memory got, uint64 notAfter, uint8 status) = reg.certificate(id);
        require(keccak256(got) == keccak256(d), "der");
        assertEq(notAfter, FAR, "notAfter");
        assertEq(status, reg.STATUS_ACTIVE(), "status");
        bytes32[] memory ids = reg.activeIds();
        assertEq(ids.length, 1, "len");
        require(ids[0] == id, "id");
    }

    function test_RevokeEmitsAndUpdates() public {
        bytes memory d = der(2, 900);
        bytes32 id = sha256(d);
        reg.issue(d, FAR);
        vm.expectEmit(true, false, false, true, address(reg));
        emit CertRevoked(id);
        reg.revoke(id);
        (, , uint8 status) = reg.certificate(id);
        assertEq(status, reg.STATUS_REVOKED(), "status");
        assertEq(reg.activeIds().length, 0, "len");
    }

    function test_UnknownCertificateIsNone() public view {
        (bytes memory d, uint64 notAfter, uint8 status) = reg.certificate(bytes32(uint256(1)));
        assertEq(d.length, 0, "der");
        assertEq(notAfter, 0, "notAfter");
        assertEq(status, reg.STATUS_NONE(), "status");
    }

    function test_OnlyOwnerCanIssue() public {
        vm.prank(STRANGER);
        vm.expectRevert(PkIotaRegistry.NotOwner.selector);
        reg.issue(der(3, 100), FAR);
    }

    function test_OnlyOwnerCanRevoke() public {
        bytes memory d = der(4, 100);
        bytes32 id = sha256(d);
        reg.issue(d, FAR);
        vm.prank(STRANGER);
        vm.expectRevert(PkIotaRegistry.NotOwner.selector);
        reg.revoke(id);
    }

    function test_OnlyOwnerCanTransfer() public {
        vm.prank(STRANGER);
        vm.expectRevert(PkIotaRegistry.NotOwner.selector);
        reg.transferOwnership(STRANGER);
    }

    function test_TwoStepOwnership() public {
        reg.transferOwnership(NEW_ADMIN);
        require(reg.owner() == address(this), "owner changed before accept");
        require(reg.pendingOwner() == NEW_ADMIN, "pending");

        vm.prank(NEW_ADMIN);
        vm.expectRevert(PkIotaRegistry.NotOwner.selector);
        reg.issue(der(5, 100), FAR);

        vm.prank(STRANGER);
        vm.expectRevert(PkIotaRegistry.NotPendingOwner.selector);
        reg.acceptOwnership();

        vm.prank(NEW_ADMIN);
        reg.acceptOwnership();
        require(reg.owner() == NEW_ADMIN, "owner");
        require(reg.pendingOwner() == address(0), "pending cleared");

        vm.prank(NEW_ADMIN);
        reg.issue(der(5, 100), FAR);

        vm.expectRevert(PkIotaRegistry.NotOwner.selector);
        reg.issue(der(6, 100), FAR);
    }

    function test_IssueRejectsEmpty() public {
        vm.expectRevert(PkIotaRegistry.EmptyCertificate.selector);
        reg.issue("", FAR);
    }

    function test_IssueRejectsExpired() public {
        vm.expectRevert(PkIotaRegistry.AlreadyExpired.selector);
        reg.issue(der(7, 100), uint64(block.timestamp));
        vm.expectRevert(PkIotaRegistry.AlreadyExpired.selector);
        reg.issue(der(7, 100), uint64(block.timestamp - 1));
        reg.issue(der(7, 100), uint64(block.timestamp + 1));
    }

    function test_IssueRejectsDuplicate() public {
        bytes memory d = der(8, 100);
        reg.issue(d, FAR);
        vm.expectRevert(PkIotaRegistry.AlreadyActive.selector);
        reg.issue(d, FAR);
    }

    function test_RevocationIsFinal() public {
        bytes memory d = der(9, 100);
        reg.issue(d, FAR);
        reg.revoke(sha256(d));
        vm.expectRevert(PkIotaRegistry.AlreadyRevoked.selector);
        reg.issue(d, FAR);
    }

    function test_RevokeRejectsUnknownAndDouble() public {
        vm.expectRevert(PkIotaRegistry.NotActive.selector);
        reg.revoke(bytes32(uint256(42)));
        bytes memory d = der(10, 100);
        bytes32 id = sha256(d);
        reg.issue(d, FAR);
        reg.revoke(id);
        vm.expectRevert(PkIotaRegistry.NotActive.selector);
        reg.revoke(id);
    }

    /// Issue 64 certificates, revoke a pseudo-random half in pseudo-random
    /// order and check that activeIds() is exactly the remaining set.
    function test_ActiveSetSwapAndPop() public {
        uint256 n = 64;
        bytes32[] memory ids = new bytes32[](n);
        bool[] memory revoked = new bool[](n);
        for (uint256 i = 0; i < n; i++) {
            bytes memory d = der(1000 + i, 64);
            ids[i] = sha256(d);
            reg.issue(d, FAR);
        }
        uint256 alive = n;
        for (uint256 k = 0; k < n / 2; k++) {
            uint256 j = uint256(keccak256(abi.encode("pick", k))) % n;
            while (revoked[j]) j = (j + 1) % n;
            reg.revoke(ids[j]);
            revoked[j] = true;
            alive--;

            bytes32[] memory act = reg.activeIds();
            assertEq(act.length, alive, "active length");
            for (uint256 a = 0; a < act.length; a++) {
                bool found = false;
                for (uint256 i = 0; i < n; i++) {
                    if (ids[i] == act[a]) {
                        require(!revoked[i], "revoked id still active");
                        found = true;
                        break;
                    }
                }
                require(found, "unknown id in active set");
                for (uint256 b = a + 1; b < act.length; b++) require(act[a] != act[b], "duplicate");
            }
        }
        for (uint256 i = 0; i < n; i++) {
            (, , uint8 status) = reg.certificate(ids[i]);
            assertEq(status, revoked[i] ? reg.STATUS_REVOKED() : reg.STATUS_ACTIVE(), "status");
        }
    }

    function test_EventsCarryTheDer() public {
        bytes memory d = der(11, 1200);
        vm.recordLogs();
        reg.issue(d, FAR);
        reg.revoke(sha256(d));
        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(logs.length, 2, "logs");
        require(logs[0].topics[0] == keccak256("CertIssued(bytes32,bytes,uint64)"), "issued topic");
        require(logs[0].topics[1] == sha256(d), "issued id");
        (bytes memory got, uint64 notAfter) = abi.decode(logs[0].data, (bytes, uint64));
        require(keccak256(got) == keccak256(d), "issued der");
        assertEq(notAfter, FAR, "issued notAfter");
        require(logs[1].topics[0] == keccak256("CertRevoked(bytes32)"), "revoked topic");
        require(logs[1].topics[1] == sha256(d), "revoked id");
        assertEq(logs[1].data.length, 0, "revoked data");
    }

    /// Gas of issue() for a 1.7 KB DER (4096-bit RSA certificate) and of
    /// revoke(); printed with -vv.
    function test_GasIssueRevoke1700() public {
        bytes memory d = der(12, 1700);
        uint256 g = gasleft();
        reg.issue(d, FAR);
        uint256 gasIssue = g - gasleft();
        g = gasleft();
        reg.revoke(sha256(d));
        uint256 gasRevoke = g - gasleft();
        emit log_named_uint("gas issue(1700 B DER)", gasIssue);
        emit log_named_uint("gas revoke", gasRevoke);
        require(gasIssue < 2_000_000, "issue too expensive");
    }

    function testFuzz_IssueRevoke(bytes calldata d, uint64 notAfter) public {
        if (d.length == 0 || notAfter <= block.timestamp) {
            vm.expectRevert(d.length == 0 ? PkIotaRegistry.EmptyCertificate.selector : PkIotaRegistry.AlreadyExpired.selector);
            reg.issue(d, notAfter);
            return;
        }
        reg.issue(d, notAfter);
        bytes32 id = sha256(d);
        (bytes memory got, uint64 na, uint8 st) = reg.certificate(id);
        require(keccak256(got) == keccak256(d) && na == notAfter && st == 1, "stored");
        reg.revoke(id);
        assertEq(reg.activeIds().length, 0, "empty");
    }
}
