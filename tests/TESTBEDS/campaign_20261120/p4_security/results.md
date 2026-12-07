# Pk-IOTA P4 security tests (P1)

Verdict = whether the OPN body (marker) left the switch. `secure` is the verdict of a correct enforcement; each variant cell is `observed` (✓ = as expected, ✗ = mismatch). For `extraction` (v1) the expected verdict is its known behaviour: `fwd` where `secure` is `blocked` is a reproduced bypass.

| case | secure | extraction | extraction_v2 | sender_check | sender_check_v2 | note |
|---|---|---|---|---|---|---|
| `allowed_opn` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ |  |
| `denied_opn` | blocked | blocked ✓ | blocked ✓ | blocked ✓ | blocked ✓ |  |
| `port_not_4840` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ | v1 parses OPC UA only on port 4840 |
| `split_mss536_allowed` | fwd | fwd ✓ | fwd ✓ | blocked ✓ | fwd ✓ | sender_check: certificate not in one segment (limitation) |
| `split_mss536_denied` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ | v1: parser error -> forwarded unchecked |
| `split_4096_mtu1500_allowed` | fwd | fwd ✓ | fwd ✓ | blocked ✓ | fwd ✓ | sender_check: certificate not in one segment (limitation) |
| `split_4096_mtu1500_denied` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ | v1: thumbprint in the second segment -> forwarded unchecked |
| `denied_body_spill` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ | v1 drops only the segment with the thumbprint |
| `thumb_straddle_allowed` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ |  |
| `thumb_straddle_denied` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ |  |
| `out_of_order_allowed` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ |  |
| `out_of_order_denied` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ |  |
| `ipv4_options` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ | v1 ignores IHL |
| `ipv4_options_allowed` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ | v1 misparses the TCP header and forwards without checking |
| `ipv4_fragments` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ |  |
| `vlan_8021q` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ |  |
| `ipv6_denied` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ |  |
| `ipv6_allowed` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ |  |
| `policy_uri_300` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ | v1: varbit<2048> overflow -> parser error -> forwarded |
| `thumb_len_32` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ | v1 does not check the length |
| `sign_mode_default` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ | v1 reads the 20 bytes after the null length |
| `sign_mode_allowed` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ |  |
| `len16_overflow` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ |  |
| `hel_opn_coalesced_denied` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ |  |
| `hel_opn_coalesced_allowed` | fwd | fwd ✓ | blocked ✓ | blocked ✓ | blocked ✓ | v2: a control message must be alone in its segment (fail-closed) |
| `partial_ack_retx_denied` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ | v2 parses the OPN at the tracked boundary (resubmit) |
| `partial_ack_retx_allowed` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ |  |
| `none_policy_allowed` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ |  |
| `none_policy_denied` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ | v1 has no knob |
| `none_policy_legacy_endpoint` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ | per-endpoint exception for a legacy device |
| `none_policy_other_legacy` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ | v1 has no knob |
| `src_quota_exceeded` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ | flow-table exhaustion: the fourth SYN is dropped (v1 keeps no state) |
| `src_quota_closed_released` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ | a closed slot no longer counts for its source |
| `src_quota_peer_rst_released` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ | a RST also releases the other direction of the connection |
| `src_quota_aborted_by_server` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ | a RST also releases the other direction of the connection |
| `src_quota_fin_with_data_released` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ | a FIN that carries data also closes the direction |
| `src_quota_embryo_expired` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ | half-open directions stop counting once expired (sweep of the flow table) |
| `src_quota_closed_by_server` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ | a direction whose peer sent FIN expires after 60 s idle (close_wait of conntrack) |
| `src_quota_expired_retaken` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ | an expired slot counts again when its direction resumes, within the quota |
| `strict_guard_split_allowed` | fwd | fwd ✓ | fwd ✓ | blocked ✓ | fwd ✓ | sender_check: certificate not in one segment (limitation) |
| `strict_guard_spoofed` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ | v1 has no guard |
| `cert_len_huge` | blocked | blocked ✓ | blocked ✓ | blocked ✓ | blocked ✓ |  |
| `sender_cert_2300B` | fwd | fwd ✓ | fwd ✓ | blocked ✓ | blocked ✓ | sender_check ladder holds at most 2047 bytes (limitation); sender_check_v2: not a DER certificate |
| `rogue_client` | blocked | fwd ✓ **(bypass)** | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | receiver-only check forwards it by design (No_Rogue_Client falsified) |
| `rogue_client_response` | blocked | blocked ✓ | blocked ✓ | blocked ✓ | blocked ✓ |  |
| `full_handshake_allowed` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ |  |
| `renewal_after_removal` | blocked | blocked ✓ | blocked ✓ | blocked ✓ | blocked ✓ |  |
| `syn_reset_after_deny` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ | v2 does not reset a denied direction on SYN |
| `non_opcua_flow` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ |  |
| `arp` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ |  |
| `non_ip_ethertype` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ |  |
| `untracked_strict` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ | v2 default: payload of untracked flows is dropped |
| `untracked_permissive_allowed` | fwd | fwd ✓ | fwd ✓ | fwd ✓ | fwd ✓ |  |
| `untracked_permissive_denied` | blocked | blocked ✓ | blocked ✓ | blocked ✓ | blocked ✓ |  |
| `untracked_permissive_split` | fwd | fwd ✓ | fwd ✓ | blocked ✓ | fwd ✓ | v2 starts tracking at the OPN; sender_check: certificate not in one segment |
| `untracked_permissive_split_denied` | blocked | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | blocked ✓ |  |
| `sender_tampered` | blocked | fwd ✓ **(bypass)** | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | receiver-only check does not inspect the sender |
| `sender_tampered_split` | blocked | fwd ✓ **(bypass)** | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | sender_check: certificate not in one segment |
| `sender_retx_tampered_pending` | blocked | fwd ✓ **(bypass)** | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | the certificate bytes that leave the switch must be the checked ones |
| `sender_retx_tampered_verified` | blocked | fwd ✓ **(bypass)** | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | the certificate bytes that leave the switch must be the checked ones |
| `sender_chain_appended` | fwd | fwd ✓ | fwd ✓ | blocked ✓ | fwd ✓ | sender_check compares the whole ByteString; sender_check_v2 only the leaf |
| `sender_removed_mid_compare` | blocked | fwd ✓ **(bypass)** | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | receiver-only check: the server certificate is still trusted |
| `sender_large_trusted` | fwd | fwd ✓ | fwd ✓ | blocked ✓ | fwd ✓ | sender_check ladder holds at most 2047 bytes (limitation) |
| `sender_large_split` | fwd | fwd ✓ | fwd ✓ | blocked ✓ | fwd ✓ | sender_check: certificate not in one segment (limitation) |
| `sender_unknown_split` | blocked | fwd ✓ **(bypass)** | fwd ✓ **(bypass)** | blocked ✓ | blocked ✓ | receiver-only check forwards it by design |

- `extraction`: 65/65 as expected, 34/65 with the secure verdict
- `extraction_v2`: 65/65 as expected, 57/65 with the secure verdict
- `sender_check`: 65/65 as expected, 56/65 with the secure verdict
- `sender_check_v2`: 65/65 as expected, 63/65 with the secure verdict
