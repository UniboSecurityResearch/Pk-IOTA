// SPDX-License-Identifier: GPL-3.0-or-later
pragma solidity ^0.8.24;

/// @title Pk-IOTA certificate registry (IOTA EVM / any EVM chain)
/// @notice The administrator publishes the DER encoding of every trusted OPC UA
/// application instance certificate and revokes it when needed. The Pk-IOTA
/// controller follows the CertIssued / CertRevoked events (or reads
/// activeIds()) and programs the P4 switches with SHA-1(der), the OPC UA
/// thumbprint, which it recomputes itself.
/// @dev A certificate is identified by sha256(der) (SHA-1 has no precompile).
/// Revocation is final: issuing the same certificate again reverts, a renewed
/// certificate is a new certificate.
contract PkIotaRegistry {
    uint8 public constant STATUS_NONE = 0;
    uint8 public constant STATUS_ACTIVE = 1;
    uint8 public constant STATUS_REVOKED = 2;

    struct Cert {
        bytes der;
        uint64 notAfter;
        uint8 status;
    }

    address public owner;
    address public pendingOwner;

    mapping(bytes32 => Cert) private certs;
    bytes32[] private active;
    /// @dev position in `active` plus one; 0 = not in the set
    mapping(bytes32 => uint256) private activeIndex;

    event CertIssued(bytes32 indexed id, bytes der, uint64 notAfter);
    event CertRevoked(bytes32 indexed id);
    event OwnershipTransferStarted(address indexed previousOwner, address indexed newOwner);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    error NotOwner();
    error NotPendingOwner();
    error EmptyCertificate();
    error AlreadyExpired();
    error AlreadyActive();
    error AlreadyRevoked();
    error NotActive();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    constructor() {
        owner = msg.sender;
        emit OwnershipTransferred(address(0), msg.sender);
    }

    // ------------------------------------------------------------------
    // Ownership (two steps)
    // ------------------------------------------------------------------

    function transferOwnership(address newOwner) external onlyOwner {
        pendingOwner = newOwner;
        emit OwnershipTransferStarted(owner, newOwner);
    }

    function acceptOwnership() external {
        if (msg.sender != pendingOwner) revert NotPendingOwner();
        emit OwnershipTransferred(owner, msg.sender);
        owner = msg.sender;
        pendingOwner = address(0);
    }

    // ------------------------------------------------------------------
    // Certificates
    // ------------------------------------------------------------------

    function issue(bytes calldata der, uint64 notAfter) external onlyOwner {
        if (der.length == 0) revert EmptyCertificate();
        if (notAfter <= block.timestamp) revert AlreadyExpired();
        bytes32 id = sha256(der);
        uint8 status = certs[id].status;
        if (status == STATUS_ACTIVE) revert AlreadyActive();
        if (status == STATUS_REVOKED) revert AlreadyRevoked();

        certs[id] = Cert({der: der, notAfter: notAfter, status: STATUS_ACTIVE});
        active.push(id);
        activeIndex[id] = active.length;
        emit CertIssued(id, der, notAfter);
    }

    function revoke(bytes32 id) external onlyOwner {
        if (certs[id].status != STATUS_ACTIVE) revert NotActive();
        certs[id].status = STATUS_REVOKED;

        // swap-and-pop removal from the active set
        uint256 idx = activeIndex[id] - 1;
        uint256 last = active.length - 1;
        if (idx != last) {
            bytes32 moved = active[last];
            active[idx] = moved;
            activeIndex[moved] = idx + 1;
        }
        active.pop();
        delete activeIndex[id];
        emit CertRevoked(id);
    }

    /// @notice Ids of issued, not revoked certificates. Expired certificates are
    /// still listed: expiry is enforced by the controller from notAfter.
    function activeIds() external view returns (bytes32[] memory) {
        return active;
    }

    function certificate(bytes32 id) external view returns (bytes memory der, uint64 notAfter, uint8 status) {
        Cert storage c = certs[id];
        return (c.der, c.notAfter, c.status);
    }
}
