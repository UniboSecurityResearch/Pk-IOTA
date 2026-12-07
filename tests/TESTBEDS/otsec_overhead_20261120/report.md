# OT Security Overhead Report

- Generated at: `2026-11-24T05:36:25.983771+00:00`
- Input dir: `/root/lorenzino/Pk-IOTA/tests/TESTBEDS/otsec_overhead_20261120`
- TCP port: `4840`
- Capture units analyzed: `15`
- Capture units excluded (listed in failed_runs.txt): `0`
- Leading window ignored in every capture unit: `1.000000 s`

## Quality

| run | switch | variants | status | reasons |
| --- | --- | --- | --- | --- |
| 1 | s1 | extraction,extraction_v2,ip_forward,opcua_forward,sender_check_v2 | pass | ok |
| 2 | s1 | extraction,extraction_v2,ip_forward,opcua_forward,sender_check_v2 | pass | ok |
| 3 | s1 | extraction,extraction_v2,ip_forward,opcua_forward,sender_check_v2 | pass | ok |

## Summary Deltas

| switch | class | metric | delta | n_pairs | baseline | candidate | delta_abs | delta_pct |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| s1 | opcua_opn_cert | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.135310 | 0.173400 | 0.038090 | 28.150084 |
| s1 | opcua_opn_cert | latency_mean_ms | extraction - opcua_forward | 3 | 0.173400 | 0.281563 | 0.108163 | 62.377847 |
| s1 | opcua_opn_cert | latency_mean_ms | extraction - ip_forward | 3 | 0.135310 | 0.281563 | 0.146253 | 108.087348 |
| s1 | opcua_opn_cert | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.173400 | 0.598210 | 0.424810 | 244.988612 |
| s1 | opcua_opn_cert | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.135310 | 0.598210 | 0.462900 | 342.103197 |
| s1 | opcua_opn_cert | latency_mean_ms | extraction_v2 - extraction | 3 | 0.281563 | 0.598210 | 0.316647 | 112.460393 |
| s1 | opcua_opn_cert | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.173400 | 3.277726 | 3.104326 | 1790.268473 |
| s1 | opcua_opn_cert | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.135310 | 3.277726 | 3.142416 | 2322.380643 |
| s1 | opcua_opn_cert | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.598210 | 3.277726 | 2.679516 | 447.921992 |
| s1 | opcua_opn_cert | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.178337 | 0.219027 | 0.040690 | 22.816399 |
| s1 | opcua_opn_cert | latency_p95_ms | extraction - opcua_forward | 3 | 0.219027 | 0.350714 | 0.131687 | 60.123367 |
| s1 | opcua_opn_cert | latency_p95_ms | extraction - ip_forward | 3 | 0.178337 | 0.350714 | 0.172377 | 96.657754 |
| s1 | opcua_opn_cert | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.219027 | 0.794967 | 0.575940 | 262.953556 |
| s1 | opcua_opn_cert | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.178337 | 0.794967 | 0.616630 | 345.766488 |
| s1 | opcua_opn_cert | latency_p95_ms | extraction_v2 - extraction | 3 | 0.350714 | 0.794967 | 0.444253 | 126.671199 |
| s1 | opcua_opn_cert | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.219027 | 3.753344 | 3.534317 | 1613.642961 |
| s1 | opcua_opn_cert | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.178337 | 3.753344 | 3.575007 | 2004.634581 |
| s1 | opcua_opn_cert | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.794967 | 3.753344 | 2.958377 | 372.138358 |
| s1 | opcua_opn_cert | unmatched_ingress | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.119363 | 0.153750 | 0.034386 | 28.808184 |
| s1 | opcua_opn_no_cert | latency_mean_ms | extraction - opcua_forward | 3 | 0.153750 | 0.201286 | 0.047536 | 30.918035 |
| s1 | opcua_opn_no_cert | latency_mean_ms | extraction - ip_forward | 3 | 0.119363 | 0.201286 | 0.081923 | 68.633143 |
| s1 | opcua_opn_no_cert | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.153750 | 0.498840 | 0.345090 | 224.448893 |
| s1 | opcua_opn_no_cert | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.119363 | 0.498840 | 0.379476 | 317.916727 |
| s1 | opcua_opn_no_cert | latency_mean_ms | extraction_v2 - extraction | 3 | 0.201286 | 0.498840 | 0.297553 | 147.825973 |
| s1 | opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.153750 | 0.526236 | 0.372486 | 242.267361 |
| s1 | opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.119363 | 0.526236 | 0.406872 | 340.868372 |
| s1 | opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.498840 | 0.526236 | 0.027396 | 5.491918 |
| s1 | opcua_opn_no_cert | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.162284 | 0.197331 | 0.035048 | 21.596474 |
| s1 | opcua_opn_no_cert | latency_p95_ms | extraction - opcua_forward | 3 | 0.197331 | 0.257333 | 0.060002 | 30.406766 |
| s1 | opcua_opn_no_cert | latency_p95_ms | extraction - ip_forward | 3 | 0.162284 | 0.257333 | 0.095050 | 58.570029 |
| s1 | opcua_opn_no_cert | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.197331 | 0.654062 | 0.456731 | 231.453886 |
| s1 | opcua_opn_no_cert | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.162284 | 0.654062 | 0.491778 | 303.036239 |
| s1 | opcua_opn_no_cert | latency_p95_ms | extraction_v2 - extraction | 3 | 0.257333 | 0.654062 | 0.396729 | 154.169240 |
| s1 | opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.197331 | 0.685930 | 0.488599 | 247.603705 |
| s1 | opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.162284 | 0.685930 | 0.523647 | 322.673849 |
| s1 | opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.654062 | 0.685930 | 0.031869 | 4.872418 |
| s1 | opcua_opn_no_cert | unmatched_ingress | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cont | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.123253 | 0.160172 | 0.036920 | 29.954307 |
| s1 | opcua_opn_cont | latency_mean_ms | extraction - opcua_forward | 3 | 0.160172 | 0.171456 | 0.011284 | 7.044878 |
| s1 | opcua_opn_cont | latency_mean_ms | extraction - ip_forward | 3 | 0.123253 | 0.171456 | 0.048203 | 39.109430 |
| s1 | opcua_opn_cont | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.160172 | 0.510345 | 0.350173 | 218.622447 |
| s1 | opcua_opn_cont | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.123253 | 0.510345 | 0.387092 | 314.063592 |
| s1 | opcua_opn_cont | latency_mean_ms | extraction_v2 - extraction | 3 | 0.171456 | 0.510345 | 0.338889 | 197.653145 |
| s1 | opcua_opn_cont | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.160172 | 3.205467 | 3.045294 | 1901.260602 |
| s1 | opcua_opn_cont | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.123253 | 3.205467 | 3.082214 | 2500.724342 |
| s1 | opcua_opn_cont | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.510345 | 3.205467 | 2.695122 | 528.097808 |
| s1 | opcua_opn_cont | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.166655 | 0.203371 | 0.036716 | 22.031474 |
| s1 | opcua_opn_cont | latency_p95_ms | extraction - opcua_forward | 3 | 0.203371 | 0.219901 | 0.016530 | 8.128175 |
| s1 | opcua_opn_cont | latency_p95_ms | extraction - ip_forward | 3 | 0.166655 | 0.219901 | 0.053247 | 31.950405 |
| s1 | opcua_opn_cont | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.203371 | 0.748634 | 0.545263 | 268.112544 |
| s1 | opcua_opn_cont | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.166655 | 0.748634 | 0.581980 | 349.213162 |
| s1 | opcua_opn_cont | latency_p95_ms | extraction_v2 - extraction | 3 | 0.219901 | 0.748634 | 0.528733 | 240.440911 |
| s1 | opcua_opn_cont | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.203371 | 3.720045 | 3.516674 | 1729.191090 |
| s1 | opcua_opn_cont | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.166655 | 3.720045 | 3.553391 | 2132.188841 |
| s1 | opcua_opn_cont | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.748634 | 3.720045 | 2.971411 | 396.910828 |
| s1 | opcua_opn_cont | unmatched_ingress | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cont | unmatched_ingress | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cont | unmatched_ingress | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cont | unmatched_ingress | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cont | unmatched_ingress | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cont | unmatched_ingress | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cont | unmatched_ingress | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cont | unmatched_ingress | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cont | unmatched_ingress | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cont | drop_rate_pct | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cont | drop_rate_pct | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cont | drop_rate_pct | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cont | drop_rate_pct | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cont | drop_rate_pct | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cont | drop_rate_pct | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cont | drop_rate_pct | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cont | drop_rate_pct | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cont | drop_rate_pct | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.124997 | 0.163106 | 0.038109 | 30.488245 |
| s1 | opcua_other | latency_mean_ms | extraction - opcua_forward | 3 | 0.163106 | 0.173321 | 0.010215 | 6.262979 |
| s1 | opcua_other | latency_mean_ms | extraction - ip_forward | 3 | 0.124997 | 0.173321 | 0.048325 | 38.660696 |
| s1 | opcua_other | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.163106 | 0.464515 | 0.301409 | 184.793247 |
| s1 | opcua_other | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.124997 | 0.464515 | 0.339519 | 271.621709 |
| s1 | opcua_other | latency_mean_ms | extraction_v2 - extraction | 3 | 0.173321 | 0.464515 | 0.291194 | 168.007964 |
| s1 | opcua_other | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.163106 | 0.506341 | 0.343235 | 210.436506 |
| s1 | opcua_other | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.124997 | 0.506341 | 0.381344 | 305.083148 |
| s1 | opcua_other | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.464515 | 0.506341 | 0.041826 | 9.004167 |
| s1 | opcua_other | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.171026 | 0.212431 | 0.041405 | 24.210037 |
| s1 | opcua_other | latency_p95_ms | extraction - opcua_forward | 3 | 0.212431 | 0.223716 | 0.011285 | 5.312383 |
| s1 | opcua_other | latency_p95_ms | extraction - ip_forward | 3 | 0.171026 | 0.223716 | 0.052691 | 30.808550 |
| s1 | opcua_other | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.212431 | 0.709216 | 0.496785 | 233.857089 |
| s1 | opcua_other | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.171026 | 0.709216 | 0.538190 | 314.684015 |
| s1 | opcua_other | latency_p95_ms | extraction_v2 - extraction | 3 | 0.223716 | 0.709216 | 0.485500 | 217.015986 |
| s1 | opcua_other | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.212431 | 0.771284 | 0.558853 | 263.075196 |
| s1 | opcua_other | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.171026 | 0.771284 | 0.600259 | 350.975836 |
| s1 | opcua_other | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.709216 | 0.771284 | 0.062068 | 8.751681 |
| s1 | opcua_other | unmatched_ingress | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.127105 | 0.155171 | 0.028066 | 22.080843 |
| s1 | opcua_all_4840 | latency_mean_ms | extraction - opcua_forward | 3 | 0.155171 | 0.170614 | 0.015443 | 9.951935 |
| s1 | opcua_all_4840 | latency_mean_ms | extraction - ip_forward | 3 | 0.127105 | 0.170614 | 0.043508 | 34.230250 |
| s1 | opcua_all_4840 | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.155171 | 0.483968 | 0.328797 | 211.893377 |
| s1 | opcua_all_4840 | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.127105 | 0.483968 | 0.356863 | 280.762065 |
| s1 | opcua_all_4840 | latency_mean_ms | extraction_v2 - extraction | 3 | 0.170614 | 0.483968 | 0.313355 | 183.663380 |
| s1 | opcua_all_4840 | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.155171 | 0.749527 | 0.594356 | 383.032863 |
| s1 | opcua_all_4840 | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.127105 | 0.749527 | 0.622422 | 489.690593 |
| s1 | opcua_all_4840 | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.483968 | 0.749527 | 0.265559 | 54.871151 |
| s1 | opcua_all_4840 | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.180960 | 0.212987 | 0.032028 | 17.698726 |
| s1 | opcua_all_4840 | latency_p95_ms | extraction - opcua_forward | 3 | 0.212987 | 0.265360 | 0.052373 | 24.589552 |
| s1 | opcua_all_4840 | latency_p95_ms | extraction - ip_forward | 3 | 0.180960 | 0.265360 | 0.084400 | 46.640316 |
| s1 | opcua_all_4840 | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.212987 | 0.756979 | 0.543992 | 255.410448 |
| s1 | opcua_all_4840 | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.180960 | 0.756979 | 0.576019 | 318.313570 |
| s1 | opcua_all_4840 | latency_p95_ms | extraction_v2 - extraction | 3 | 0.265360 | 0.756979 | 0.491619 | 185.265049 |
| s1 | opcua_all_4840 | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.212987 | 3.419399 | 3.206412 | 1505.447761 |
| s1 | opcua_all_4840 | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.180960 | 3.419399 | 3.238440 | 1789.591568 |
| s1 | opcua_all_4840 | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.756979 | 3.419399 | 2.662420 | 351.716535 |
| s1 | opcua_all_4840 | unmatched_ingress | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |

Artifacts:
- `per_run.csv`
- `summary.csv`
- `quality.csv`
- `report.md`
