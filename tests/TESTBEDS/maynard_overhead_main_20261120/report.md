# Maynard Overhead Report

- Generated at: `2026-12-09T15:46:23.745203+00:00`
- Input dir: `/root/lorenzino/Pk-IOTA/tests/TESTBEDS/maynard_overhead_main_20261120`
- TCP port: `8666`
- Capture units analyzed: `15`
- Capture units excluded (listed in failed_runs.txt): `0`
- Leading window ignored in every capture unit: `0.000000 s`

## Quality

| run | variants | status | reasons |
| --- | --- | --- | --- |
| 1 | extraction,extraction_v2,ip_forward,opcua_forward,sender_check_v2 | pass | ok |
| 2 | extraction,extraction_v2,ip_forward,opcua_forward,sender_check_v2 | pass | ok |
| 3 | extraction,extraction_v2,ip_forward,opcua_forward,sender_check_v2 | pass | ok |

## Summary Deltas

| class | metric | delta | n_pairs | baseline | candidate | delta_abs | delta_pct |
| --- | --- | --- | --- | --- | --- | --- | --- |
| opcua_opn_cert | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.174888 | 0.217124 | 0.042236 | 24.150232 |
| opcua_opn_cert | latency_mean_ms | extraction - opcua_forward | 3 | 0.217124 | 0.330194 | 0.113070 | 52.076280 |
| opcua_opn_cert | latency_mean_ms | extraction - ip_forward | 3 | 0.174888 | 0.330194 | 0.155306 | 88.803054 |
| opcua_opn_cert | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.217124 | 0.689044 | 0.471920 | 217.350524 |
| opcua_opn_cert | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.174888 | 0.689044 | 0.514156 | 293.991411 |
| opcua_opn_cert | latency_mean_ms | extraction_v2 - extraction | 3 | 0.330194 | 0.689044 | 0.358850 | 108.678516 |
| opcua_opn_cert | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.217124 | 3.585227 | 3.368104 | 1551.236251 |
| opcua_opn_cert | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.174888 | 3.585227 | 3.410339 | 1950.013633 |
| opcua_opn_cert | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.689044 | 3.585227 | 2.896184 | 420.319371 |
| opcua_opn_cert | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.239690 | 0.307639 | 0.067949 | 28.348806 |
| opcua_opn_cert | latency_p95_ms | extraction - opcua_forward | 3 | 0.307639 | 0.469287 | 0.161648 | 52.544562 |
| opcua_opn_cert | latency_p95_ms | extraction - ip_forward | 3 | 0.239690 | 0.469287 | 0.229597 | 95.789125 |
| opcua_opn_cert | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.307639 | 0.850677 | 0.543038 | 176.517696 |
| opcua_opn_cert | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.239690 | 0.850677 | 0.610987 | 254.907162 |
| opcua_opn_cert | latency_p95_ms | extraction_v2 - extraction | 3 | 0.469287 | 0.850677 | 0.381390 | 81.270110 |
| opcua_opn_cert | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.307639 | 4.616658 | 4.309018 | 1400.671661 |
| opcua_opn_cert | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.239690 | 4.616658 | 4.376968 | 1826.094164 |
| opcua_opn_cert | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.850677 | 4.616658 | 3.765980 | 442.703662 |
| opcua_opn_cert | unmatched_ingress | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.157984 | 0.189201 | 0.031217 | 19.759545 |
| opcua_opn_no_cert | latency_mean_ms | extraction - opcua_forward | 3 | 0.189201 | 0.232299 | 0.043098 | 22.779015 |
| opcua_opn_no_cert | latency_mean_ms | extraction - ip_forward | 3 | 0.157984 | 0.232299 | 0.074315 | 47.039590 |
| opcua_opn_no_cert | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.189201 | 0.593678 | 0.404477 | 213.781661 |
| opcua_opn_no_cert | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.157984 | 0.593678 | 0.435694 | 275.783490 |
| opcua_opn_no_cert | latency_mean_ms | extraction_v2 - extraction | 3 | 0.232299 | 0.593678 | 0.361379 | 155.566199 |
| opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.189201 | 0.657884 | 0.468683 | 247.717058 |
| opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.157984 | 0.657884 | 0.499900 | 316.424367 |
| opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.593678 | 0.657884 | 0.064206 | 10.814971 |
| opcua_opn_no_cert | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.197252 | 0.245730 | 0.048478 | 24.576954 |
| opcua_opn_no_cert | latency_p95_ms | extraction - opcua_forward | 3 | 0.245730 | 0.313361 | 0.067631 | 27.522639 |
| opcua_opn_no_cert | latency_p95_ms | extraction - ip_forward | 3 | 0.197252 | 0.313361 | 0.116110 | 58.863820 |
| opcua_opn_no_cert | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.245730 | 0.692765 | 0.447035 | 181.921087 |
| opcua_opn_no_cert | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.197252 | 0.692765 | 0.495513 | 251.208703 |
| opcua_opn_no_cert | latency_p95_ms | extraction_v2 - extraction | 3 | 0.313361 | 0.692765 | 0.379403 | 121.075323 |
| opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.245730 | 0.774622 | 0.528892 | 215.232859 |
| opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.197252 | 0.774622 | 0.577370 | 292.707494 |
| opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.692765 | 0.774622 | 0.081857 | 11.815992 |
| opcua_opn_no_cert | unmatched_ingress | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cont | latency_mean_ms | opcua_forward - ip_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | latency_mean_ms | extraction - opcua_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | latency_mean_ms | extraction - ip_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | latency_mean_ms | extraction_v2 - opcua_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | latency_mean_ms | extraction_v2 - ip_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | latency_mean_ms | extraction_v2 - extraction | 0 | nan | nan | nan | nan |
| opcua_opn_cont | latency_mean_ms | sender_check_v2 - opcua_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | latency_mean_ms | sender_check_v2 - ip_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | latency_mean_ms | sender_check_v2 - extraction_v2 | 0 | nan | nan | nan | nan |
| opcua_opn_cont | latency_p95_ms | opcua_forward - ip_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | latency_p95_ms | extraction - opcua_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | latency_p95_ms | extraction - ip_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | latency_p95_ms | extraction_v2 - opcua_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | latency_p95_ms | extraction_v2 - ip_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | latency_p95_ms | extraction_v2 - extraction | 0 | nan | nan | nan | nan |
| opcua_opn_cont | latency_p95_ms | sender_check_v2 - opcua_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | latency_p95_ms | sender_check_v2 - ip_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | latency_p95_ms | sender_check_v2 - extraction_v2 | 0 | nan | nan | nan | nan |
| opcua_opn_cont | unmatched_ingress | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cont | unmatched_ingress | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cont | unmatched_ingress | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cont | unmatched_ingress | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cont | unmatched_ingress | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cont | unmatched_ingress | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cont | unmatched_ingress | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cont | unmatched_ingress | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cont | unmatched_ingress | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cont | drop_rate_pct | opcua_forward - ip_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | drop_rate_pct | extraction - opcua_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | drop_rate_pct | extraction - ip_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | drop_rate_pct | extraction_v2 - opcua_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | drop_rate_pct | extraction_v2 - ip_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | drop_rate_pct | extraction_v2 - extraction | 0 | nan | nan | nan | nan |
| opcua_opn_cont | drop_rate_pct | sender_check_v2 - opcua_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | drop_rate_pct | sender_check_v2 - ip_forward | 0 | nan | nan | nan | nan |
| opcua_opn_cont | drop_rate_pct | sender_check_v2 - extraction_v2 | 0 | nan | nan | nan | nan |
| opcua_other | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.187299 | 0.234632 | 0.047333 | 25.271318 |
| opcua_other | latency_mean_ms | extraction - opcua_forward | 3 | 0.234632 | 0.255587 | 0.020955 | 8.930948 |
| opcua_other | latency_mean_ms | extraction - ip_forward | 3 | 0.187299 | 0.255587 | 0.068288 | 36.459234 |
| opcua_other | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.234632 | 0.543116 | 0.308483 | 131.475114 |
| opcua_other | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.187299 | 0.543116 | 0.355816 | 189.971925 |
| opcua_other | latency_mean_ms | extraction_v2 - extraction | 3 | 0.255587 | 0.543116 | 0.287528 | 112.497108 |
| opcua_other | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.234632 | 0.595635 | 0.361003 | 153.858864 |
| opcua_other | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.187299 | 0.595635 | 0.408336 | 218.012344 |
| opcua_other | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.543116 | 0.595635 | 0.052520 | 9.670046 |
| opcua_other | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.267665 | 0.339429 | 0.071764 | 26.811164 |
| opcua_other | latency_p95_ms | extraction - opcua_forward | 3 | 0.339429 | 0.375350 | 0.035922 | 10.583002 |
| opcua_other | latency_p95_ms | extraction - ip_forward | 3 | 0.267665 | 0.375350 | 0.107686 | 40.231591 |
| opcua_other | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.339429 | 0.699997 | 0.360568 | 106.228050 |
| opcua_other | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.267665 | 0.699997 | 0.432332 | 161.520190 |
| opcua_other | latency_p95_ms | extraction_v2 - extraction | 3 | 0.375350 | 0.699997 | 0.324647 | 86.491637 |
| opcua_other | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.339429 | 0.762701 | 0.423272 | 124.701475 |
| opcua_other | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.267665 | 0.762701 | 0.495036 | 184.946556 |
| opcua_other | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.699997 | 0.762701 | 0.062704 | 8.957766 |
| opcua_other | unmatched_ingress | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.187273 | 0.234593 | 0.047321 | 25.268331 |
| opcua_all_8666 | latency_mean_ms | extraction - opcua_forward | 3 | 0.234593 | 0.255680 | 0.021087 | 8.988701 |
| opcua_all_8666 | latency_mean_ms | extraction - ip_forward | 3 | 0.187273 | 0.255680 | 0.068408 | 36.528327 |
| opcua_all_8666 | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.234593 | 0.543330 | 0.308737 | 131.604985 |
| opcua_all_8666 | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.187273 | 0.543330 | 0.356057 | 190.127700 |
| opcua_all_8666 | latency_mean_ms | extraction_v2 - extraction | 3 | 0.255680 | 0.543330 | 0.287650 | 112.503666 |
| opcua_all_8666 | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.234593 | 0.599698 | 0.365104 | 155.632704 |
| opcua_all_8666 | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.187273 | 0.599698 | 0.412425 | 220.226822 |
| opcua_all_8666 | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.543330 | 0.599698 | 0.056367 | 10.374439 |
| opcua_all_8666 | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.267665 | 0.339429 | 0.071764 | 26.811164 |
| opcua_all_8666 | latency_p95_ms | extraction - opcua_forward | 3 | 0.339429 | 0.375986 | 0.036558 | 10.770311 |
| opcua_all_8666 | latency_p95_ms | extraction - ip_forward | 3 | 0.267665 | 0.375986 | 0.108322 | 40.469121 |
| opcua_all_8666 | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.339429 | 0.700315 | 0.360886 | 106.321705 |
| opcua_all_8666 | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.267665 | 0.700315 | 0.432650 | 161.638955 |
| opcua_all_8666 | latency_p95_ms | extraction_v2 - extraction | 3 | 0.375986 | 0.700315 | 0.324329 | 86.260833 |
| opcua_all_8666 | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.339429 | 0.764688 | 0.425259 | 125.286818 |
| opcua_all_8666 | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.267665 | 0.764688 | 0.497023 | 185.688836 |
| opcua_all_8666 | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.700315 | 0.764688 | 0.064373 | 9.192011 |
| opcua_all_8666 | unmatched_ingress | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |

Artifacts:
- `per_run.csv`
- `summary.csv`
- `quality.csv`
- `report.md`
