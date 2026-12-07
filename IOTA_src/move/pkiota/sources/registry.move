/// Pk-IOTA certificate registry on IOTA (Rebased, Move).
///
/// The administrator, holder of the AdminCap minted at publication, publishes
/// the DER encoding of every trusted OPC UA application instance certificate
/// and revokes it when needed. The Pk-IOTA controller follows the CertIssued /
/// CertRevoked events and programs the P4 switches with SHA-1(der), the OPC UA
/// thumbprint, which it recomputes itself.
///
/// A certificate is identified by sha2_256(der). Revocation is final: issuing
/// the same certificate again aborts, a renewed certificate is a new one.
module pkiota::registry;

use iota::clock::Clock;
use iota::event;
use iota::table::{Self, Table};
use std::hash;

const STATUS_NONE: u8 = 0;
const STATUS_ACTIVE: u8 = 1;
const STATUS_REVOKED: u8 = 2;

const EEmptyCertificate: u64 = 1;
const EAlreadyExpired: u64 = 2;
const EAlreadyActive: u64 = 3;
const EAlreadyRevoked: u64 = 4;
const ENotActive: u64 = 5;

/// Capability of the Pk-IOTA administrator.
public struct AdminCap has key, store {
    id: UID,
}

/// Shared registry of the issued certificates, keyed by sha2_256(der).
public struct Registry has key {
    id: UID,
    certs: Table<vector<u8>, CertInfo>,
}

public struct CertInfo has store, copy, drop {
    der: vector<u8>,
    not_after_ms: u64,
    status: u8,
}

public struct CertIssued has copy, drop {
    registry: ID,
    key: vector<u8>,
    der: vector<u8>,
    not_after_ms: u64,
}

public struct CertRevoked has copy, drop {
    registry: ID,
    key: vector<u8>,
}

fun init(ctx: &mut TxContext) {
    transfer::transfer(AdminCap { id: object::new(ctx) }, ctx.sender());
    transfer::share_object(Registry { id: object::new(ctx), certs: table::new(ctx) });
}

/// Publish a trusted certificate valid until not_after_ms (Unix ms).
public fun issue(
    _: &AdminCap,
    reg: &mut Registry,
    der: vector<u8>,
    not_after_ms: u64,
    clock: &Clock,
    _ctx: &mut TxContext,
) {
    assert!(!der.is_empty(), EEmptyCertificate);
    assert!(not_after_ms > clock.timestamp_ms(), EAlreadyExpired);
    let key = hash::sha2_256(der);
    if (reg.certs.contains(key)) {
        assert!(reg.certs.borrow(key).status != STATUS_ACTIVE, EAlreadyActive);
        abort EAlreadyRevoked
    };
    reg.certs.add(key, CertInfo { der, not_after_ms, status: STATUS_ACTIVE });
    event::emit(CertIssued { registry: object::id(reg), key, der, not_after_ms });
}

/// Revoke an active certificate, identified by sha2_256(der).
public fun revoke(_: &AdminCap, reg: &mut Registry, key: vector<u8>, _ctx: &mut TxContext) {
    assert!(reg.certs.contains(key), ENotActive);
    let registry = object::id(reg);
    let info = reg.certs.borrow_mut(key);
    assert!(info.status == STATUS_ACTIVE, ENotActive);
    info.status = STATUS_REVOKED;
    event::emit(CertRevoked { registry, key });
}

/// (der, not_after_ms, status) of a certificate; status 0 if unknown,
/// 1 active, 2 revoked. Expiry is enforced by the controller.
public fun certificate(reg: &Registry, key: vector<u8>): (vector<u8>, u64, u8) {
    if (!reg.certs.contains(key)) return (vector[], 0, STATUS_NONE);
    let info = reg.certs.borrow(key);
    (info.der, info.not_after_ms, info.status)
}

public fun status_active(): u8 { STATUS_ACTIVE }

public fun status_revoked(): u8 { STATUS_REVOKED }

#[test_only]
public fun init_for_testing(ctx: &mut TxContext) {
    init(ctx)
}
