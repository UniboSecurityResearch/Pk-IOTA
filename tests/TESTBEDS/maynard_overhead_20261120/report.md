# Maynard Overhead Report

- Generated at: `2026-11-24T00:54:40.893959+00:00`
- Input dir: `/root/lorenzino/Pk-IOTA/tests/TESTBEDS/maynard_overhead_20261120`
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
| opcua_opn_cert | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.145793 | 0.189424 | 0.043631 | 29.926410 |
| opcua_opn_cert | latency_mean_ms | extraction - opcua_forward | 3 | 0.189424 | 0.314569 | 0.125146 | 66.066709 |
| opcua_opn_cert | latency_mean_ms | extraction - ip_forward | 3 | 0.145793 | 0.314569 | 0.168777 | 115.764513 |
| opcua_opn_cert | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.189424 | 0.666793 | 0.477370 | 252.011747 |
| opcua_opn_cert | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.145793 | 0.666793 | 0.521000 | 357.356228 |
| opcua_opn_cert | latency_mean_ms | extraction_v2 - extraction | 3 | 0.314569 | 0.666793 | 0.352224 | 111.970087 |
| opcua_opn_cert | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.189424 | 3.816621 | 3.627197 | 1914.860499 |
| opcua_opn_cert | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.145793 | 3.816621 | 3.670828 | 2517.835923 |
| opcua_opn_cert | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.666793 | 3.816621 | 3.149827 | 472.384449 |
| opcua_opn_cert | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.185649 | 0.234683 | 0.049035 | 26.412671 |
| opcua_opn_cert | latency_p95_ms | extraction - opcua_forward | 3 | 0.234683 | 0.381390 | 0.146707 | 62.512699 |
| opcua_opn_cert | latency_p95_ms | extraction - ip_forward | 3 | 0.185649 | 0.381390 | 0.195742 | 105.436644 |
| opcua_opn_cert | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.234683 | 0.795285 | 0.560602 | 238.875720 |
| opcua_opn_cert | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.185649 | 0.795285 | 0.609636 | 328.381849 |
| opcua_opn_cert | latency_p95_ms | extraction_v2 - extraction | 3 | 0.381390 | 0.795285 | 0.413895 | 108.522609 |
| opcua_opn_cert | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.234683 | 5.798260 | 5.563577 | 2370.673891 |
| opcua_opn_cert | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.185649 | 5.798260 | 5.612612 | 3023.244863 |
| opcua_opn_cert | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.795285 | 5.798260 | 5.002975 | 629.079644 |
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
| opcua_opn_no_cert | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.140587 | 0.189940 | 0.049353 | 35.104579 |
| opcua_opn_no_cert | latency_mean_ms | extraction - opcua_forward | 3 | 0.189940 | 0.283885 | 0.093945 | 49.460251 |
| opcua_opn_no_cert | latency_mean_ms | extraction - ip_forward | 3 | 0.140587 | 0.283885 | 0.143298 | 101.927643 |
| opcua_opn_no_cert | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.189940 | 0.614190 | 0.424250 | 223.359833 |
| opcua_opn_no_cert | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.140587 | 0.614190 | 0.473603 | 336.873940 |
| opcua_opn_no_cert | latency_mean_ms | extraction_v2 - extraction | 3 | 0.283885 | 0.614190 | 0.330305 | 116.351726 |
| opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.189940 | 0.634019 | 0.444078 | 233.799163 |
| opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.140587 | 0.634019 | 0.493431 | 350.977954 |
| opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.614190 | 0.634019 | 0.019828 | 3.228394 |
| opcua_opn_no_cert | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.186682 | 0.277599 | 0.090917 | 48.701575 |
| opcua_opn_no_cert | latency_p95_ms | extraction - opcua_forward | 3 | 0.277599 | 0.682990 | 0.405391 | 146.034927 |
| opcua_opn_no_cert | latency_p95_ms | extraction - ip_forward | 3 | 0.186682 | 0.682990 | 0.496308 | 265.857812 |
| opcua_opn_no_cert | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.277599 | 0.746965 | 0.469367 | 169.081019 |
| opcua_opn_no_cert | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.186682 | 0.746965 | 0.560284 | 300.127714 |
| opcua_opn_no_cert | latency_p95_ms | extraction_v2 - extraction | 3 | 0.682990 | 0.746965 | 0.063976 | 9.367000 |
| opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.277599 | 0.722249 | 0.444651 | 160.177498 |
| opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.186682 | 0.722249 | 0.535568 | 286.888037 |
| opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.746965 | 0.722249 | -0.024716 | -3.308863 |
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
| opcua_other | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.180618 | 0.230174 | 0.049556 | 27.437081 |
| opcua_other | latency_mean_ms | extraction - opcua_forward | 3 | 0.230174 | 0.225537 | -0.004637 | -2.014672 |
| opcua_other | latency_mean_ms | extraction - ip_forward | 3 | 0.180618 | 0.225537 | 0.044919 | 24.869642 |
| opcua_other | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.230174 | 0.516753 | 0.286579 | 124.505641 |
| opcua_other | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.180618 | 0.516753 | 0.336136 | 186.103436 |
| opcua_other | latency_mean_ms | extraction_v2 - extraction | 3 | 0.225537 | 0.516753 | 0.291217 | 129.121692 |
| opcua_other | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.230174 | 0.568379 | 0.338205 | 146.934734 |
| opcua_other | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.180618 | 0.568379 | 0.387762 | 214.686417 |
| opcua_other | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.516753 | 0.568379 | 0.051626 | 9.990436 |
| opcua_other | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.271241 | 0.335375 | 0.064135 | 23.644887 |
| opcua_other | latency_p95_ms | extraction - opcua_forward | 3 | 0.335375 | 0.308990 | -0.026385 | -7.867299 |
| opcua_other | latency_p95_ms | extraction - ip_forward | 3 | 0.271241 | 0.308990 | 0.037750 | 13.917375 |
| opcua_other | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.335375 | 0.652075 | 0.316699 | 94.431280 |
| opcua_other | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.271241 | 0.652075 | 0.380834 | 140.404336 |
| opcua_other | latency_p95_ms | extraction_v2 - extraction | 3 | 0.308990 | 0.652075 | 0.343084 | 111.033951 |
| opcua_other | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.335375 | 0.695070 | 0.359694 | 107.251185 |
| opcua_other | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.271241 | 0.695070 | 0.423829 | 156.255494 |
| opcua_other | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.652075 | 0.695070 | 0.042995 | 6.593541 |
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
| opcua_all_8666 | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.180432 | 0.229973 | 0.049541 | 27.456867 |
| opcua_all_8666 | latency_mean_ms | extraction - opcua_forward | 3 | 0.229973 | 0.225902 | -0.004071 | -1.770392 |
| opcua_all_8666 | latency_mean_ms | extraction - ip_forward | 3 | 0.180432 | 0.225902 | 0.045470 | 25.200381 |
| opcua_all_8666 | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.229973 | 0.517367 | 0.287393 | 124.968153 |
| opcua_all_8666 | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.180432 | 0.517367 | 0.336934 | 186.737360 |
| opcua_all_8666 | latency_mean_ms | extraction_v2 - extraction | 3 | 0.225902 | 0.517367 | 0.291465 | 129.022754 |
| opcua_all_8666 | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.229973 | 0.576590 | 0.346617 | 150.720517 |
| opcua_all_8666 | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.180432 | 0.576590 | 0.396158 | 219.560517 |
| opcua_all_8666 | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.517367 | 0.576590 | 0.059224 | 11.447116 |
| opcua_all_8666 | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.271241 | 0.334978 | 0.063737 | 23.498389 |
| opcua_all_8666 | latency_p95_ms | extraction - opcua_forward | 3 | 0.334978 | 0.310024 | -0.024954 | -7.449585 |
| opcua_all_8666 | latency_p95_ms | extraction - ip_forward | 3 | 0.271241 | 0.310024 | 0.038783 | 14.298271 |
| opcua_all_8666 | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.334978 | 0.653267 | 0.318289 | 95.017794 |
| opcua_all_8666 | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.271241 | 0.653267 | 0.382026 | 140.843832 |
| opcua_all_8666 | latency_p95_ms | extraction_v2 - extraction | 3 | 0.310024 | 0.653267 | 0.343243 | 110.715201 |
| opcua_all_8666 | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.334978 | 0.698725 | 0.363747 | 108.588375 |
| opcua_all_8666 | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.271241 | 0.698725 | 0.427485 | 157.603282 |
| opcua_all_8666 | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.653267 | 0.698725 | 0.045458 | 6.958637 |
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
