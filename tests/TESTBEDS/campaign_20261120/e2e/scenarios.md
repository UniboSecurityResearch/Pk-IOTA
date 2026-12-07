| scenario | description | evm_extraction | evm_extraction_v2 | evm_ip_forward | evm_sender_check_v2 | file_extraction | file_extraction_v2 | file_ip_forward | file_sender_check_v2 | move_extraction | move_extraction_v2 | move_ip_forward | move_sender_check_v2 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| E1 | legitimate session, empty ledger | fail ✓ | fail ✓ | ok ✓ | fail ✓ | fail ✓ | fail ✓ | ok ✓ | fail ✓ | fail ✓ | fail ✓ | ok ✓ | fail ✓ |
| E2 | legitimate session, certificates issued | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ |
| E2b | legitimate session, OPN split over TCP segments (MSS 536) | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ |
| E3 | rogue server (own certificate) | fail ✓ | fail ✓ | ok ✓ | fail ✓ | fail ✓ | fail ✓ | ok ✓ | fail ✓ | fail ✓ | fail ✓ | ok ✓ | fail ✓ |
| E4 | rogue client (own certificate) | fail ✓ | fail ✓ | ok ✓ | fail ✓ | fail ✓ | fail ✓ | ok ✓ | fail ✓ | fail ✓ | fail ✓ | ok ✓ | fail ✓ |
| E11 | rogue OPN (with certificate) delivered to the server | ok ✓ | ok ✓ | ok ✓ | fail ✓ | ok ✓ | ok ✓ | ok ✓ | fail ✓ | ok ✓ | ok ✓ | ok ✓ | fail ✓ |
| E5 | middleperson (rogue certificates on both sides) | fail ✓ | fail ✓ | ok ✓ | fail ✓ | fail ✓ | fail ✓ | ok ✓ | fail ✓ | fail ✓ | fail ✓ | ok ✓ | fail ✓ |
| E10a | rogue client advertising MSS 536 | ok ✓ | fail ✓ | ok ✓ | fail ✓ | ok ✓ | fail ✓ | ok ✓ | fail ✓ | ok ✓ | fail ✓ | ok ✓ | fail ✓ |
| E10b | rogue server on port 4841 | ok ✓ | fail ✓ | ok ✓ | fail ✓ | ok ✓ | fail ✓ | ok ✓ | fail ✓ | ok ✓ | fail ✓ | ok ✓ | fail ✓ |
| E10c | rogue server advertising MSS 536 | ok ✓ | fail ✓ | ok ✓ | fail ✓ | ok ✓ | fail ✓ | ok ✓ | fail ✓ | ok ✓ | fail ✓ | ok ✓ | fail ✓ |
| E12 | SecurityPolicy None session | fail ✓ | fail ✓ | fail ✓ | fail ✓ | fail ✓ | fail ✓ | fail ✓ | fail ✓ | fail ✓ | fail ✓ | fail ✓ | fail ✓ |
| E6 | new session after revocation of the client certificate | fail ✓ | fail ✓ | ok ✓ | fail ✓ | fail ✓ | fail ✓ | ok ✓ | fail ✓ | fail ✓ | fail ✓ | ok ✓ | fail ✓ |
| E6b | session held across renewals survives the revocation | fail ✓ | fail ✓ | ok ✓ | fail ✓ | fail ✓ | fail ✓ | ok ✓ | fail ✓ | fail ✓ | fail ✓ | ok ✓ | fail ✓ |
| E7 | new client certificate after a revocation | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ |
| E7r | re-issuing a revoked certificate is refused | refused ✓ | refused ✓ | refused ✓ | refused ✓ | refused ✓ | refused ✓ | refused ✓ | refused ✓ | refused ✓ | refused ✓ | refused ✓ | refused ✓ |
| E8 | session after the ledger notAfter | fail ✓ | fail ✓ | ok ✓ | fail ✓ | fail ✓ | fail ✓ | ok ✓ | fail ✓ | fail ✓ | fail ✓ | ok ✓ | fail ✓ |
| E9 | rogue client after a non-administrator issuance attempt (rc=1) | fail ✓ | fail ✓ | ok ✓ | fail ✓ |  |  |  |  | fail ✓ | fail ✓ | ok ✓ | fail ✓ |
| W1 | certificate with a 1024-bit RSA key refused by the controller policy | rejected ✓ | rejected ✓ | rejected ✓ | rejected ✓ | rejected ✓ | rejected ✓ | rejected ✓ | rejected ✓ | rejected ✓ | rejected ✓ | rejected ✓ | rejected ✓ |
| A1 | certificate issued by the new administrator after a rotation (rc transfer=0 new=0) | ok ✓ | ok ✓ | ok ✓ | ok ✓ |  |  |  |  | ok ✓ | ok ✓ | ok ✓ | ok ✓ |
| A1old | issuance by the old administrator after the rotation is refused | refused ✓ | refused ✓ | refused ✓ | refused ✓ |  |  |  |  | refused ✓ | refused ✓ | refused ✓ | refused ✓ |
| D1 | legitimate session after a 30 s SYN flood from the adversary's address | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ |
| D2 | legitimate session after a 30 s SYN flood with spoofed source addresses | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ |
| R1legit | legitimate session after a controller restart | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ |
| R1rogue | rogue client after a controller restart | fail ✓ | fail ✓ | ok ✓ | fail ✓ | fail ✓ | fail ✓ | ok ✓ | fail ✓ | fail ✓ | fail ✓ | ok ✓ | fail ✓ |
| R1held | session open across a controller restart | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ |
| R2legit | legitimate session after a switch restart | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ |
| R2rogue | rogue client after a switch restart | fail ✓ | fail ✓ | ok ✓ | fail ✓ | fail ✓ | fail ✓ | ok ✓ | fail ✓ | fail ✓ | fail ✓ | ok ✓ | fail ✓ |
| G1 | GUI published on the host port 3333 with authentication | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ | ok ✓ |

324/324 scenario outcomes as expected.
