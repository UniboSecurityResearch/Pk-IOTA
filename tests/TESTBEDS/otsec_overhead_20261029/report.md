# OT Security Overhead Report

- Generated at: `2026-11-08T19:35:01.259087+00:00`
- Input dir: `/root/lorenzino/Pk-IOTA/tests/TESTBEDS/otsec_overhead_20261029`
- TCP port: `4840`
- Capture units analyzed: `18`
- Capture units excluded (listed in failed_runs.txt): `0`
- Leading window ignored in every capture unit: `1.000000 s`

## Quality

| run | switch | variants | status | reasons |
| --- | --- | --- | --- | --- |
| 1 | s1 | extraction,extraction_v2,ip_forward,opcua_forward,sender_check,sender_check_v2 | pass | ok |
| 2 | s1 | extraction,extraction_v2,ip_forward,opcua_forward,sender_check,sender_check_v2 | pass | ok |
| 3 | s1 | extraction,extraction_v2,ip_forward,opcua_forward,sender_check,sender_check_v2 | pass | ok |

## Summary Deltas

| switch | class | metric | delta | n_pairs | baseline | candidate | delta_abs | delta_pct |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| s1 | opcua_opn_cert | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.133687 | 0.171477 | 0.037791 | 28.268088 |
| s1 | opcua_opn_cert | latency_mean_ms | extraction - opcua_forward | 3 | 0.171477 | 0.278369 | 0.106891 | 62.335393 |
| s1 | opcua_opn_cert | latency_mean_ms | extraction - ip_forward | 3 | 0.133687 | 0.278369 | 0.144682 | 108.224504 |
| s1 | opcua_opn_cert | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.171477 | 0.494567 | 0.323089 | 188.415111 |
| s1 | opcua_opn_cert | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.133687 | 0.494567 | 0.360880 | 269.944549 |
| s1 | opcua_opn_cert | latency_mean_ms | extraction_v2 - extraction | 3 | 0.278369 | 0.494567 | 0.216198 | 77.666193 |
| s1 | opcua_opn_cert | latency_mean_ms | sender_check - opcua_forward | 3 | 0.171477 | 1.287218 | 1.115741 | 650.663320 |
| s1 | opcua_opn_cert | latency_mean_ms | sender_check - ip_forward | 3 | 0.133687 | 1.287218 | 1.153531 | 862.861488 |
| s1 | opcua_opn_cert | latency_mean_ms | sender_check - extraction_v2 | 3 | 0.494567 | 1.287218 | 0.792651 | 160.271841 |
| s1 | opcua_opn_cert | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.171477 | 2.806545 | 2.635067 | 1536.684816 |
| s1 | opcua_opn_cert | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.133687 | 2.806545 | 2.672858 | 1999.344320 |
| s1 | opcua_opn_cert | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.494567 | 2.806545 | 2.311978 | 467.475403 |
| s1 | opcua_opn_cert | latency_mean_ms | sender_check_v2 - sender_check | 3 | 1.287218 | 2.806545 | 1.519327 | 118.031809 |
| s1 | opcua_opn_cert | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.175397 | 0.219027 | 0.043631 | 24.875396 |
| s1 | opcua_opn_cert | latency_p95_ms | extraction - opcua_forward | 3 | 0.219027 | 0.344912 | 0.125885 | 57.474601 |
| s1 | opcua_opn_cert | latency_p95_ms | extraction - ip_forward | 3 | 0.175397 | 0.344912 | 0.169516 | 96.647032 |
| s1 | opcua_opn_cert | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.219027 | 0.635703 | 0.416676 | 190.239478 |
| s1 | opcua_opn_cert | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.175397 | 0.635703 | 0.460307 | 262.437698 |
| s1 | opcua_opn_cert | latency_p95_ms | extraction_v2 - extraction | 3 | 0.344912 | 0.635703 | 0.290791 | 84.308756 |
| s1 | opcua_opn_cert | latency_p95_ms | sender_check - opcua_forward | 3 | 0.219027 | 1.506726 | 1.287699 | 587.917271 |
| s1 | opcua_opn_cert | latency_p95_ms | sender_check - ip_forward | 3 | 0.175397 | 1.506726 | 1.331329 | 759.039420 |
| s1 | opcua_opn_cert | latency_p95_ms | sender_check - extraction_v2 | 3 | 0.635703 | 1.506726 | 0.871023 | 137.017127 |
| s1 | opcua_opn_cert | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.219027 | 3.272772 | 3.053745 | 1394.230769 |
| s1 | opcua_opn_cert | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.175397 | 3.272772 | 3.097375 | 1765.926597 |
| s1 | opcua_opn_cert | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.635703 | 3.272772 | 2.637068 | 414.826853 |
| s1 | opcua_opn_cert | latency_p95_ms | sender_check_v2 - sender_check | 3 | 1.506726 | 3.272772 | 1.766046 | 117.210823 |
| s1 | opcua_opn_cert | unmatched_ingress | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | sender_check - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | sender_check - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | sender_check - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | unmatched_ingress | sender_check_v2 - sender_check | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | sender_check - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | sender_check - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | sender_check - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_cert | drop_rate_pct | sender_check_v2 - sender_check | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.116049 | 0.152175 | 0.036125 | 31.129373 |
| s1 | opcua_opn_no_cert | latency_mean_ms | extraction - opcua_forward | 3 | 0.152175 | 0.198486 | 0.046312 | 30.433198 |
| s1 | opcua_opn_no_cert | latency_mean_ms | extraction - ip_forward | 3 | 0.116049 | 0.198486 | 0.082437 | 71.036235 |
| s1 | opcua_opn_no_cert | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.152175 | 0.401585 | 0.249410 | 163.897369 |
| s1 | opcua_opn_no_cert | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.116049 | 0.401585 | 0.285536 | 246.046966 |
| s1 | opcua_opn_no_cert | latency_mean_ms | extraction_v2 - extraction | 3 | 0.198486 | 0.401585 | 0.203099 | 102.323774 |
| s1 | opcua_opn_no_cert | latency_mean_ms | sender_check - opcua_forward | 3 | 0.152175 | 0.402622 | 0.250447 | 164.578742 |
| s1 | opcua_opn_no_cert | latency_mean_ms | sender_check - ip_forward | 3 | 0.116049 | 0.402622 | 0.286573 | 246.940446 |
| s1 | opcua_opn_no_cert | latency_mean_ms | sender_check - extraction_v2 | 3 | 0.401585 | 0.402622 | 0.001037 | 0.258196 |
| s1 | opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.152175 | 0.419610 | 0.267435 | 175.741892 |
| s1 | opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.116049 | 0.419610 | 0.303560 | 261.578615 |
| s1 | opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.401585 | 0.419610 | 0.018024 | 4.488307 |
| s1 | opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - sender_check | 3 | 0.402622 | 0.419610 | 0.016987 | 4.219217 |
| s1 | opcua_opn_no_cert | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.155369 | 0.196377 | 0.041008 | 26.393862 |
| s1 | opcua_opn_no_cert | latency_p95_ms | extraction - opcua_forward | 3 | 0.196377 | 0.252803 | 0.056426 | 28.733306 |
| s1 | opcua_opn_no_cert | latency_p95_ms | extraction - ip_forward | 3 | 0.155369 | 0.252803 | 0.097434 | 62.710997 |
| s1 | opcua_opn_no_cert | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.196377 | 0.528256 | 0.331879 | 169.000405 |
| s1 | opcua_opn_no_cert | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.155369 | 0.528256 | 0.372887 | 240.000000 |
| s1 | opcua_opn_no_cert | latency_p95_ms | extraction_v2 - extraction | 3 | 0.252803 | 0.528256 | 0.275453 | 108.959447 |
| s1 | opcua_opn_no_cert | latency_p95_ms | sender_check - opcua_forward | 3 | 0.196377 | 0.514905 | 0.318527 | 162.201538 |
| s1 | opcua_opn_no_cert | latency_p95_ms | sender_check - ip_forward | 3 | 0.155369 | 0.514905 | 0.359535 | 231.406650 |
| s1 | opcua_opn_no_cert | latency_p95_ms | sender_check - extraction_v2 | 3 | 0.528256 | 0.514905 | -0.013351 | -2.527456 |
| s1 | opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.196377 | 0.552336 | 0.355959 | 181.262647 |
| s1 | opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.155369 | 0.552336 | 0.396967 | 255.498721 |
| s1 | opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.528256 | 0.552336 | 0.024080 | 4.558447 |
| s1 | opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - sender_check | 3 | 0.514905 | 0.552336 | 0.037432 | 7.269640 |
| s1 | opcua_opn_no_cert | unmatched_ingress | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | sender_check - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | sender_check - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | sender_check - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | unmatched_ingress | sender_check_v2 - sender_check | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | sender_check - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | sender_check - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | sender_check - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_opn_no_cert | drop_rate_pct | sender_check_v2 - sender_check | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.123183 | 0.161096 | 0.037913 | 30.777971 |
| s1 | opcua_other | latency_mean_ms | extraction - opcua_forward | 3 | 0.161096 | 0.170978 | 0.009882 | 6.134092 |
| s1 | opcua_other | latency_mean_ms | extraction - ip_forward | 3 | 0.123183 | 0.170978 | 0.047795 | 38.800011 |
| s1 | opcua_other | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.161096 | 0.337609 | 0.176513 | 109.570302 |
| s1 | opcua_other | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.123183 | 0.337609 | 0.214426 | 174.071788 |
| s1 | opcua_other | latency_mean_ms | extraction_v2 - extraction | 3 | 0.170978 | 0.337609 | 0.166631 | 97.458045 |
| s1 | opcua_other | latency_mean_ms | sender_check - opcua_forward | 3 | 0.161096 | 0.414949 | 0.253853 | 157.579135 |
| s1 | opcua_other | latency_mean_ms | sender_check - ip_forward | 3 | 0.123183 | 0.414949 | 0.291766 | 236.856765 |
| s1 | opcua_other | latency_mean_ms | sender_check - extraction_v2 | 3 | 0.337609 | 0.414949 | 0.077340 | 22.908223 |
| s1 | opcua_other | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.161096 | 0.601318 | 0.440223 | 273.267611 |
| s1 | opcua_other | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.123183 | 0.601318 | 0.478136 | 388.151807 |
| s1 | opcua_other | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.337609 | 0.601318 | 0.263709 | 78.110929 |
| s1 | opcua_other | latency_mean_ms | sender_check_v2 - sender_check | 3 | 0.414949 | 0.601318 | 0.186369 | 44.913761 |
| s1 | opcua_other | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.168403 | 0.209729 | 0.041326 | 24.539877 |
| s1 | opcua_other | latency_p95_ms | extraction - opcua_forward | 3 | 0.209729 | 0.220935 | 0.011206 | 5.342933 |
| s1 | opcua_other | latency_p95_ms | extraction - ip_forward | 3 | 0.168403 | 0.220935 | 0.052532 | 31.193959 |
| s1 | opcua_other | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.209729 | 0.474453 | 0.264724 | 126.222054 |
| s1 | opcua_other | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.168403 | 0.474453 | 0.306050 | 181.736668 |
| s1 | opcua_other | latency_p95_ms | extraction_v2 - extraction | 3 | 0.220935 | 0.474453 | 0.253518 | 114.748201 |
| s1 | opcua_other | latency_p95_ms | sender_check - opcua_forward | 3 | 0.209729 | 1.139641 | 0.929912 | 443.387647 |
| s1 | opcua_other | latency_p95_ms | sender_check - ip_forward | 3 | 0.168403 | 1.139641 | 0.971238 | 576.734309 |
| s1 | opcua_other | latency_p95_ms | sender_check - extraction_v2 | 3 | 0.474453 | 1.139641 | 0.665188 | 140.201005 |
| s1 | opcua_other | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.209729 | 2.835910 | 2.626181 | 1252.178856 |
| s1 | opcua_other | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.168403 | 2.835910 | 2.667507 | 1584.001888 |
| s1 | opcua_other | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.474453 | 2.835910 | 2.361457 | 497.721943 |
| s1 | opcua_other | latency_p95_ms | sender_check_v2 - sender_check | 3 | 1.139641 | 2.835910 | 1.696269 | 148.842399 |
| s1 | opcua_other | unmatched_ingress | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | sender_check - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | sender_check - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | sender_check - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | unmatched_ingress | sender_check_v2 - sender_check | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | sender_check - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | sender_check - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | sender_check - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_other | drop_rate_pct | sender_check_v2 - sender_check | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.125803 | 0.153738 | 0.027934 | 22.204769 |
| s1 | opcua_all_4840 | latency_mean_ms | extraction - opcua_forward | 3 | 0.153738 | 0.167824 | 0.014086 | 9.162497 |
| s1 | opcua_all_4840 | latency_mean_ms | extraction - ip_forward | 3 | 0.125803 | 0.167824 | 0.042021 | 33.401777 |
| s1 | opcua_all_4840 | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.153738 | 0.349390 | 0.195653 | 127.264057 |
| s1 | opcua_all_4840 | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.125803 | 0.349390 | 0.223587 | 177.727516 |
| s1 | opcua_all_4840 | latency_mean_ms | extraction_v2 - extraction | 3 | 0.167824 | 0.349390 | 0.181567 | 108.188768 |
| s1 | opcua_all_4840 | latency_mean_ms | sender_check - opcua_forward | 3 | 0.153738 | 0.417313 | 0.263576 | 171.445184 |
| s1 | opcua_all_4840 | latency_mean_ms | sender_check - ip_forward | 3 | 0.125803 | 0.417313 | 0.291510 | 231.718959 |
| s1 | opcua_all_4840 | latency_mean_ms | sender_check - extraction_v2 | 3 | 0.349390 | 0.417313 | 0.067923 | 19.440437 |
| s1 | opcua_all_4840 | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.153738 | 0.573176 | 0.419439 | 272.827602 |
| s1 | opcua_all_4840 | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.125803 | 0.573176 | 0.447373 | 355.613109 |
| s1 | opcua_all_4840 | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.349390 | 0.573176 | 0.223786 | 64.050403 |
| s1 | opcua_all_4840 | latency_mean_ms | sender_check_v2 - sender_check | 3 | 0.417313 | 0.573176 | 0.155863 | 37.349131 |
| s1 | opcua_all_4840 | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.181039 | 0.212034 | 0.030994 | 17.120281 |
| s1 | opcua_all_4840 | latency_p95_ms | extraction - opcua_forward | 3 | 0.212034 | 0.259717 | 0.047684 | 22.488756 |
| s1 | opcua_all_4840 | latency_p95_ms | extraction - ip_forward | 3 | 0.181039 | 0.259717 | 0.078678 | 43.459175 |
| s1 | opcua_all_4840 | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.212034 | 0.520945 | 0.308911 | 145.689655 |
| s1 | opcua_all_4840 | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.181039 | 0.520945 | 0.339905 | 187.752414 |
| s1 | opcua_all_4840 | latency_p95_ms | extraction_v2 - extraction | 3 | 0.259717 | 0.520945 | 0.261227 | 100.581395 |
| s1 | opcua_all_4840 | latency_p95_ms | sender_check - opcua_forward | 3 | 0.212034 | 1.162052 | 0.950019 | 448.050975 |
| s1 | opcua_all_4840 | latency_p95_ms | sender_check - ip_forward | 3 | 0.181039 | 1.162052 | 0.981013 | 541.878841 |
| s1 | opcua_all_4840 | latency_p95_ms | sender_check - extraction_v2 | 3 | 0.520945 | 1.162052 | 0.641108 | 123.066362 |
| s1 | opcua_all_4840 | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.212034 | 2.848307 | 2.636274 | 1243.328336 |
| s1 | opcua_all_4840 | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.181039 | 2.848307 | 2.667268 | 1473.309921 |
| s1 | opcua_all_4840 | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.520945 | 2.848307 | 2.327363 | 446.758200 |
| s1 | opcua_all_4840 | latency_p95_ms | sender_check_v2 - sender_check | 3 | 1.162052 | 2.848307 | 1.686255 | 145.110108 |
| s1 | opcua_all_4840 | unmatched_ingress | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | sender_check - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | sender_check - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | sender_check - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | unmatched_ingress | sender_check_v2 - sender_check | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | sender_check - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | sender_check - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | sender_check - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| s1 | opcua_all_4840 | drop_rate_pct | sender_check_v2 - sender_check | 3 | 0.000000 | 0.000000 | 0.000000 | nan |

Artifacts:
- `per_run.csv`
- `summary.csv`
- `quality.csv`
- `report.md`
