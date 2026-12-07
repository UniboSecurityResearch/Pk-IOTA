# Pk-IOTA formal analysis (Tamarin)

| File | Content |
| --- | --- |
| `pk-iota.spthy` | OPC UA GetEndpoints + OpenSecureChannel (SignAndEncrypt) + key-confirmed CreateSession through a P4 switch whose `thumbprint_table` is programmed from the IOTA ledger, with certificate revocation. One theory, several switch configurations (below). |
| `gds.spthy` | The same handshake with conventional certificate management: endpoints check trust lists distributed by a GDS (push and pull), bootstrapped either with a pinned GDS key or trust-on-first-use. |
| `run_proofs.sh` | Runs every lemma of every configuration in its own capped process (lemmas that exhaust the heap are retried alone with `--retry-mem`), writes `results/<config>/<lemma>.txt` and `results/summary.csv`, and fails if a lemma is incomplete or differs from `expected_results.csv`. |
| `expected_results.csv` | Expected outcome of every lemma in every configuration. |

```bash
./run_proofs.sh                      # everything: 2 jobs x 4 GB heap by default
./run_proofs.sh --jobs 3 --mem 8g --retry-mem 16g   # as run for the paper
./run_proofs.sh pkiota_receiver baseline
tamarin-prover --prove -D=BASELINE pk-iota.spthy   # one configuration by hand
```

Each `tamarin-prover` process is capped with the GHC runtime option `-M`
(`--mem`): a lemma that needs more stops with "heap exhausted" instead of
exhausting the machine's memory. Peak memory is about `--jobs` x `--mem`.
Proving all lemmas of a configuration in a single process is much more
memory-hungry: the `-D=TAP` configuration exceeded 10 GB that way.

Tested with tamarin-prover 1.12.0 and Maude 3.1 (results in
`tests/TESTBEDS/formal_20261027c/`; 115/115 results match `expected_results.csv`). Tamarin warns that Maude 3.2 is
unsupported; use one of the versions it lists.

## Configurations of `pk-iota.spthy`

All configurations share every rule except the switch forwarding rules (and
`Uplink` for `TAP`), so a difference in the results is caused only by the
in-network check.

| `run_proofs.sh` name | Flags | Switch behaviour | P4 program |
| --- | --- | --- | --- |
| `baseline` | `-D=BASELINE` | Forwards every OPN. | `ip_forward` / `opcua_forward` |
| `pkiota_fail_open` | `-D=FAIL_OPEN` | Receiver check, but the adversary can make any OPN skip it (split over TCP segments, small MSS, other port, IP options ...: the parser errors are forwarded). | `extraction` (v1, `testbeds/*/s1/opcua_extraction.p4`) |
| `pkiota_receiver` | none | Forwards an OPN only if its `ReceiverCertificateThumbprint` is in `thumbprint_table`; fail-closed. | `extraction_v2` (`testbeds/p4src`) |
| `pkiota_sender_check` | `-D=SENDER_CHECK` | Also requires the `SenderCertificate` to be trusted. | `sender_check` and `sender_check_v2` (`testbeds/p4src`) |
| `*_tap` | `-D=TAP` | The adversary also observes what endpoints send before it reaches the switch. | deployment without dedicated switch ports |

The packet-level tests of `testbeds/p4tests` (P1) and the Kathara scenarios of
`testbeds/pkiota_e2e` check that each program behaves as its configuration:
v1 reproduces the bypasses that `FAIL_OPEN` abstracts, v2 and sender_check
block them.

Both sender checks implement the same abstraction, "the certificate in the OPN
is one of the trusted ones": `sender_check` matches the whole certificate in
one table entry; `sender_check_v2` selects the trusted certificate by its
serial number and compares every byte of the leaf with it, also when it spans
several TCP segments. The serial only selects what to compare with, so the
check is exact in both. The CA chain that may follow the leaf in the
SenderCertificate is not inspected; in the model the certificate is the leaf,
whose key signs the OPN.

## Threat model and abstraction

- **Ledger**: authentic channel from the administrator (readable, not forgeable).
  **Controller -> switch**: secure channel. The administrator publishes only
  legitimate certificates.
- **Network**: Dolev-Yao, including the switch ports. The adversary reads every
  OPN the switch forwards, injects any OPN into the switch, mints certificates
  `<Name, pk(x)>` for any application name with its own keys (rogue
  certificates), and can compromise any application's long-term key
  (`Compromise`). Goals are stated for uncompromised peers; attack witnesses
  require no compromise at all.
- **Deployment assumption** (all configurations without `TAP`): every OPC UA
  endpoint is attached directly to a Pk-IOTA switch port, so what an endpoint
  sends becomes visible only once the switch forwards it.
- **OPN message**: `<'OPN', SenderCertificate, ReceiverThumbprint,
  aenc(<Body, sign(<header, Body>)>, receiver key)>`. Header in clear (what the
  P4 parser reads), signature over header and body, then encryption. A
  certificate is `<Name, PublicKey>`; its thumbprint is `h(certificate)`.
  Endpoints do not validate peer certificates themselves (auto-accept): trust
  is enforced only by the switch.
- **Channel key** `h(<nc, ns>)`, confirmed by the CreateSession request and
  response (MAC under the key).
- **Revocation**: the administrator may revoke any published certificate;
  the controller deletes its entry. A lookup that matches a thumbprint must
  happen before its removal, and a removed thumbprint is never installed
  again (restrictions `Lookup_Before_Removal`, `Removed_Is_Final`): re-issuing
  means publishing a new certificate, as the registries enforce.
- **Packet freshness**: every OPN the switch forwards carries a fresh tag; an
  endpoint accepts an OPN response only if the switch forwarded it after the
  endpoint sent its request (restriction `Response_After_Request`: TCP
  discards a segment of a connection that does not exist yet). Responses are
  otherwise not bound to requests: request ids are predictable. Without this
  restriction the adversary could pre-position a forged response before a
  revocation and have the client consume it later, an artefact of the
  abstraction.
- **Not modelled**: SecurityPolicy None (allowed by `pkiota_policy` for
  GetEndpoints; servers must not expose None endpoints), certificate expiry
  (handled by the controller exactly like a revocation), request ids and
  sequence numbers.

## Lemmas

| Lemma | Meaning |
| --- | --- |
| `Executable` | A full honest run (OPN + CreateSession) completes. |
| `No_Rogue_Client` / `No_Rogue_Server` | OPN-level non-injective agreement: an endpoint accepts an OPN from peer P only if P produced it for that endpoint. |
| `Key_secrecy` | Classic OPC UA guarantee: if both peers used each other's genuine certificates, `h(<nc, ns>)` is secret. |
| `Channel_Key_Secrecy_Client` / `_Server` | Every channel key an endpoint derives is secret, whatever certificate it was handed. |
| `Channel_Key_Secrecy_Client_attack` | Witness (exists-trace, no key compromise): a client establishes a session that no server holds, on a key the adversary knows. Verified = `Channel_Key_Secrecy_Client` is falsified. |
| `Session_Auth_Client` / `_Server` | An endpoint establishes a session only if the peer derived the same key. |
| `Rogue_Client_exists`, `Rogue_Server_exists`, `Middleperson_exists` | Attack witnesses (exists-trace, no key compromise). Verified = the attack exists. |
| `Executable_Revocation` | A certificate is revoked and removed, and an honest session still completes afterwards. |
| `Revocation_Secrecy_Client` / `Revocation_Session_Client` | A client that sends its OPN after the server certificate was removed from the switch never derives a key the adversary knows / never establishes a session, even if the server key is compromised. |
| `Revocation_Secrecy_Server` / `Revocation_Session_Server` | The same for a server answering an OPN forwarded after the client certificate was removed (requests already in flight at the removal are not covered). |

## Results (`expected_results.csv`)

`V` = verified, `F` = falsified. For the three `*_exists` witnesses, `V` means
an attack trace exists.

| Lemma | baseline | pkiota_fail_open | pkiota_receiver | pkiota_sender_check | pkiota_receiver_tap | pkiota_sender_check_tap |
| --- | :-: | :-: | :-: | :-: | :-: | :-: |
| Executable | V | V | V | V | V | V |
| No_Rogue_Client | F | F | **F** | V | F | V |
| No_Rogue_Server | F | F | **F** | V | F | V |
| Key_secrecy | V | V | V | V | V | V |
| Channel_Key_Secrecy_Client | F | F¹ | V | V | F | V |
| Channel_Key_Secrecy_Client_attack | V | V | F | F | V | F |
| Channel_Key_Secrecy_Server | F | F | V | V | F | V |
| Session_Auth_Client | F | F | V | V | F | V |
| Session_Auth_Server | F | F | V | V | F | V |
| Rogue_Client_exists | V | V | F | F | V | F |
| Rogue_Server_exists | V | V | F | F | V | F |
| Middleperson_exists | V | V | F | F | V | F |
| Executable_Revocation | V | V | V | V | V | V |
| Revocation_Secrecy_Client | F | F | V | V | F | V |
| Revocation_Session_Client | F | F | V | V | F | V |
| Revocation_Secrecy_Server | F | F | V | V | F | V |
| Revocation_Session_Server | F | F | V | V | F | V |

¹ The all-traces search of `Channel_Key_Secrecy_Client` does not terminate
in `FAIL_OPEN` (heap exhausted at 16 GB, timeout after 1 h, also with the
`c`/`C` heuristics and `--bound=20`). The exists-trace witness
`Channel_Key_Secrecy_Client_attack` is verified in 13 steps: a client
establishes a session, with no compromised key at all, on a key the
adversary knows, so the lemma is falsified. `expected_results.csv` marks it
`falsified-by:Channel_Key_Secrecy_Client_attack`, and `run_proofs.sh` does
not run it.

Reading the table:

- **Implemented check (receiver thumbprint).** The sender writes the receiver
  thumbprint, so a rogue OPN that names a legitimate peer passes the switch
  and the endpoint accepts it (`No_Rogue_*` falsified). However, every OPN an
  honest endpoint sends to a certificate outside the table is dropped, so a
  rogue peer never learns the honest nonce. It can therefore never derive the
  channel key: no rogue or middleperson *session* can be established.
- **The deployment assumption matters.** If the adversary can observe the
  endpoint uplink (`TAP`), it reads that nonce before the switch drops the
  message, and the receiver-only check gives the same results as no check.
- **Sender-certificate check.** Rogue OPNs never reach an endpoint. All
  properties hold, including OPN-level agreement, with or without `TAP`.
- **Fail-open parser (v1).** If the adversary can make an OPN skip the check
  (which the first P4 program allowed: an OPN split over TCP segments, a
  small advertised MSS, another port, IP options ...), every attack of the
  baseline comes back: the check must be fail-closed (`extraction_v2`).
- **Revocation.** Once the controller has removed a revoked certificate,
  a compromised key of that certificate gives the adversary no session and no
  channel key with honest peers, under the same deployment assumption as the
  other goals (with `TAP` only the sender check keeps it: the forged response
  of a revoked server is dropped because its sender is no longer trusted).

## GDS model (`gds.spthy`)

- `*_Pinned` lemmas hold for nodes that never accepted an unverified GDS key.
- `*_Bootstrap` witnesses show the attacks enabled by a trust-on-first-use
  bootstrap, separately for push and pull.

| Lemma | Type | Result |
| --- | :-: | :-: |
| Executable_Push / Executable_Pull | exists | V |
| Trusted_Only_Legitimate_Pinned | all | V |
| No_Rogue_Client_Pinned / No_Rogue_Server_Pinned | all | V |
| Channel_Key_Secrecy_Client_Pinned / _Server_Pinned | all | V |
| Rogue_Client_exists_GDS_{Push,Pull}_Bootstrap | exists | V (attack) |
| Rogue_Server_exists_GDS_{Push,Pull}_Bootstrap | exists | V (attack) |
| Middleperson_exists_GDS_{Push,Pull}_Bootstrap | exists | V (attack) |

The `Rogue_*` witnesses state that the victim establishes a session with a
certificate `<Name, pkM>` whose key belongs to the adversary (`AdvKey`),
installed from a trust list signed with the GDS key accepted unverified. The
`Middleperson_*` witnesses state that C and S establish a session with each
other on a key the adversary knows.
