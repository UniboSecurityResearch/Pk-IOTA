#[test_only]
module pkiota::registry_tests;

use iota::clock::{Self, Clock};
use iota::test_scenario::{Self as ts, Scenario};
use pkiota::registry::{Self, AdminCap, Registry};
use std::hash;

const ADMIN: address = @0xA;
const OTHER: address = @0xB;
const NOW_MS: u64 = 1_800_000_000_000;
const FAR_MS: u64 = 4_102_444_800_000;

fun der(seed: u8, len: u64): vector<u8> {
    let mut v = vector[];
    let mut i = 0;
    while (i < len) {
        v.push_back(((((seed as u64) + i) % 256) as u8));
        i = i + 1;
    };
    v
}

fun start(): (Scenario, Clock) {
    let mut sc = ts::begin(ADMIN);
    registry::init_for_testing(sc.ctx());
    let mut clk = clock::create_for_testing(sc.ctx());
    clk.set_for_testing(NOW_MS);
    sc.next_tx(ADMIN);
    (sc, clk)
}

fun finish(sc: Scenario, clk: Clock) {
    clk.destroy_for_testing();
    sc.end();
}

#[test]
fun issue_then_revoke() {
    let (mut sc, clk) = start();
    let cap = sc.take_from_sender<AdminCap>();
    let mut reg = sc.take_shared<Registry>();
    let d = der(1, 1200);
    let key = hash::sha2_256(d);

    registry::issue(&cap, &mut reg, d, FAR_MS, &clk, sc.ctx());
    let (got, not_after, status) = registry::certificate(&reg, key);
    assert!(got == der(1, 1200));
    assert!(not_after == FAR_MS);
    assert!(status == registry::status_active());

    registry::revoke(&cap, &mut reg, key, sc.ctx());
    let (_, _, status) = registry::certificate(&reg, key);
    assert!(status == registry::status_revoked());

    sc.return_to_sender(cap);
    ts::return_shared(reg);
    let effects = sc.next_tx(ADMIN);
    assert!(effects.num_user_events() == 2);
    finish(sc, clk);
}

#[test]
fun unknown_certificate_is_none() {
    let (sc, clk) = start();
    let reg = sc.take_shared<Registry>();
    let (d, not_after, status) = registry::certificate(&reg, b"nope");
    assert!(d.is_empty() && not_after == 0 && status == 0);
    ts::return_shared(reg);
    finish(sc, clk);
}

#[test]
#[expected_failure]
fun only_admin_holds_the_cap() {
    let (mut sc, clk) = start();
    sc.next_tx(OTHER);
    let cap = sc.take_from_sender<AdminCap>();
    sc.return_to_sender(cap);
    finish(sc, clk);
}

#[test]
#[expected_failure(abort_code = registry::EEmptyCertificate)]
fun issue_rejects_empty() {
    let (mut sc, clk) = start();
    let cap = sc.take_from_sender<AdminCap>();
    let mut reg = sc.take_shared<Registry>();
    registry::issue(&cap, &mut reg, vector[], FAR_MS, &clk, sc.ctx());
    abort 0
}

#[test]
#[expected_failure(abort_code = registry::EAlreadyExpired)]
fun issue_rejects_expired() {
    let (mut sc, clk) = start();
    let cap = sc.take_from_sender<AdminCap>();
    let mut reg = sc.take_shared<Registry>();
    registry::issue(&cap, &mut reg, der(2, 64), NOW_MS, &clk, sc.ctx());
    abort 0
}

#[test]
fun issue_accepts_one_ms_ahead() {
    let (mut sc, clk) = start();
    let cap = sc.take_from_sender<AdminCap>();
    let mut reg = sc.take_shared<Registry>();
    registry::issue(&cap, &mut reg, der(3, 64), NOW_MS + 1, &clk, sc.ctx());
    sc.return_to_sender(cap);
    ts::return_shared(reg);
    finish(sc, clk);
}

#[test]
#[expected_failure(abort_code = registry::EAlreadyActive)]
fun issue_rejects_duplicate() {
    let (mut sc, clk) = start();
    let cap = sc.take_from_sender<AdminCap>();
    let mut reg = sc.take_shared<Registry>();
    registry::issue(&cap, &mut reg, der(4, 64), FAR_MS, &clk, sc.ctx());
    registry::issue(&cap, &mut reg, der(4, 64), FAR_MS, &clk, sc.ctx());
    abort 0
}

#[test]
#[expected_failure(abort_code = registry::EAlreadyRevoked)]
fun revocation_is_final() {
    let (mut sc, clk) = start();
    let cap = sc.take_from_sender<AdminCap>();
    let mut reg = sc.take_shared<Registry>();
    let d = der(5, 64);
    registry::issue(&cap, &mut reg, d, FAR_MS, &clk, sc.ctx());
    registry::revoke(&cap, &mut reg, hash::sha2_256(der(5, 64)), sc.ctx());
    registry::issue(&cap, &mut reg, der(5, 64), FAR_MS, &clk, sc.ctx());
    abort 0
}

#[test]
#[expected_failure(abort_code = registry::ENotActive)]
fun revoke_rejects_unknown() {
    let (mut sc, _clk) = start();
    let cap = sc.take_from_sender<AdminCap>();
    let mut reg = sc.take_shared<Registry>();
    registry::revoke(&cap, &mut reg, b"unknown", sc.ctx());
    abort 0
}

#[test]
#[expected_failure(abort_code = registry::ENotActive)]
fun revoke_rejects_double() {
    let (mut sc, clk) = start();
    let cap = sc.take_from_sender<AdminCap>();
    let mut reg = sc.take_shared<Registry>();
    let key = hash::sha2_256(der(6, 64));
    registry::issue(&cap, &mut reg, der(6, 64), FAR_MS, &clk, sc.ctx());
    registry::revoke(&cap, &mut reg, key, sc.ctx());
    registry::revoke(&cap, &mut reg, key, sc.ctx());
    abort 0
}
