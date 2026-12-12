# OT Security Overhead Report

- Generated at: `2026-12-12T04:34:59.511361+00:00`
- Input dir: `/root/lorenzino/Pk-IOTA/tests/TESTBEDS/otsec_overhead_main_20261120`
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
| s1 | opcua_opn_cert | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.133557 | 0.173711 | 0.040155 | 30.065510 |
| s1 | opcua_opn_cert | latency_mean_ms | extraction - opcua_forward | 3 | 0.173711 | 0.283692 | 0.109981 | 63.312600 |
| s1 | opcua_opn_cert | latency_mean_ms | extraction - ip_forward | 3 | 0.133557 | 0.283692 | 0.150136 | 112.413366 |
| s1 | opcua_opn_cert | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.173711 | 0.596910 | 0.423199 | 243.622108 |
| s1 | opcua_opn_cert | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.133557 | 0.596910 | 0.463353 | 346.933849 |
| s1 | opcua_opn_cert | latency_mean_ms | extraction_v2 - extraction | 3 | 0.283692 | 0.596910 | 0.313218 | 110.407592 |
| s1 | opcua_opn_cert | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.173711 | 3.284931 | 3.111220 | 1791.030009 |
| s1 | opcua_opn_cert | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.133557 | 3.284931 | 3.151374 | 2359.577832 |
| s1 | opcua_opn_cert | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.596910 | 3.284931 | 2.688021 | 450.322567 |
| s1 | opcua_opn_cert | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.176032 | 0.222365 | 0.046333 | 26.320542 |
| s1 | opcua_opn_cert | latency_p95_ms | extraction - opcua_forward | 3 | 0.222365 | 0.353336 | 0.130971 | 58.899214 |
| s1 | opcua_opn_cert | latency_p95_ms | extraction - ip_forward | 3 | 0.176032 | 0.353336 | 0.177304 | 100.722348 |
| s1 | opcua_opn_cert | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.222365 | 0.776768 | 0.554403 | 249.320944 |
| s1 | opcua_opn_cert | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.176032 | 0.776768 | 0.600735 | 341.264108 |
| s1 | opcua_opn_cert | latency_p95_ms | extraction_v2 - extraction | 3 | 0.353336 | 0.776768 | 0.423431 | 119.838057 |
| s1 | opcua_opn_cert | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.222365 | 3.739278 | 3.516912 | 1581.593996 |
| s1 | opcua_opn_cert | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.176032 | 3.739278 | 3.563245 | 2024.198646 |
| s1 | opcua_opn_cert | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.776768 | 3.739278 | 2.962510 | 381.389400 |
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
| s1 | opcua_opn_no_cert | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.116266 | 0.154563 | 0.038297 | 32.939313 |
| s1 | opcua_opn_no_cert | latency_mean_ms | extraction - opcua_forward | 3 | 0.154563 | 0.204420 | 0.049857 | 32.257109 |
| s1 | opcua_opn_no_cert | latency_mean_ms | extraction - ip_forward | 3 | 0.116266 | 0.204420 | 0.088154 | 75.821692 |
| s1 | opcua_opn_no_cert | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.154563 | 0.492238 | 0.337675 | 218.471650 |
| s1 | opcua_opn_no_cert | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.116266 | 0.492238 | 0.375972 | 323.374024 |
| s1 | opcua_opn_no_cert | latency_mean_ms | extraction_v2 - extraction | 3 | 0.204420 | 0.492238 | 0.287818 | 140.797378 |
| s1 | opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.154563 | 0.522898 | 0.368335 | 238.307968 |
| s1 | opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.116266 | 0.522898 | 0.406632 | 349.744289 |
| s1 | opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.492238 | 0.522898 | 0.030660 | 6.228598 |
| s1 | opcua_opn_no_cert | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.156005 | 0.200033 | 0.044028 | 28.222109 |
| s1 | opcua_opn_no_cert | latency_p95_ms | extraction - opcua_forward | 3 | 0.200033 | 0.262658 | 0.062625 | 31.307112 |
| s1 | opcua_opn_no_cert | latency_p95_ms | extraction - ip_forward | 3 | 0.156005 | 0.262658 | 0.106653 | 68.364748 |
| s1 | opcua_opn_no_cert | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.200033 | 0.648975 | 0.448942 | 224.433850 |
| s1 | opcua_opn_no_cert | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.156005 | 0.648975 | 0.492970 | 315.995925 |
| s1 | opcua_opn_no_cert | latency_p95_ms | extraction_v2 - extraction | 3 | 0.262658 | 0.648975 | 0.386318 | 147.080182 |
| s1 | opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.200033 | 0.684261 | 0.484228 | 242.073897 |
| s1 | opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.156005 | 0.684261 | 0.528256 | 338.614366 |
| s1 | opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.648975 | 0.684261 | 0.035286 | 5.437179 |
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
| s1 | opcua_opn_cont | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.120675 | 0.160938 | 0.040263 | 33.364415 |
| s1 | opcua_opn_cont | latency_mean_ms | extraction - opcua_forward | 3 | 0.160938 | 0.174046 | 0.013109 | 8.145120 |
| s1 | opcua_opn_cont | latency_mean_ms | extraction - ip_forward | 3 | 0.120675 | 0.174046 | 0.053371 | 44.227107 |
| s1 | opcua_opn_cont | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.160938 | 0.511020 | 0.350082 | 217.526640 |
| s1 | opcua_opn_cont | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.120675 | 0.511020 | 0.390345 | 323.467547 |
| s1 | opcua_opn_cont | latency_mean_ms | extraction_v2 - extraction | 3 | 0.174046 | 0.511020 | 0.336973 | 193.611621 |
| s1 | opcua_opn_cont | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.160938 | 3.214613 | 3.053675 | 1897.428813 |
| s1 | opcua_opn_cont | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.120675 | 3.214613 | 3.093938 | 2563.859258 |
| s1 | opcua_opn_cont | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.511020 | 3.214613 | 2.703593 | 529.058656 |
| s1 | opcua_opn_cont | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.160615 | 0.207663 | 0.047048 | 29.292429 |
| s1 | opcua_opn_cont | latency_p95_ms | extraction - opcua_forward | 3 | 0.207663 | 0.227292 | 0.019630 | 9.452736 |
| s1 | opcua_opn_cont | latency_p95_ms | extraction - ip_forward | 3 | 0.160615 | 0.227292 | 0.066678 | 41.514102 |
| s1 | opcua_opn_cont | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.207663 | 0.756025 | 0.548363 | 264.064294 |
| s1 | opcua_opn_cont | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.160615 | 0.756025 | 0.595411 | 370.707571 |
| s1 | opcua_opn_cont | latency_p95_ms | extraction_v2 - extraction | 3 | 0.227292 | 0.756025 | 0.528733 | 232.622378 |
| s1 | opcua_opn_cont | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.207663 | 3.714641 | 3.506978 | 1688.786835 |
| s1 | opcua_opn_cont | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.160615 | 3.714641 | 3.554026 | 2212.765957 |
| s1 | opcua_opn_cont | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.756025 | 3.714641 | 2.958616 | 391.338169 |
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
| s1 | opcua_other | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.123425 | 0.163214 | 0.039789 | 32.237761 |
| s1 | opcua_other | latency_mean_ms | extraction - opcua_forward | 3 | 0.163214 | 0.175106 | 0.011892 | 7.286148 |
| s1 | opcua_other | latency_mean_ms | extraction - ip_forward | 3 | 0.123425 | 0.175106 | 0.051681 | 41.872800 |
| s1 | opcua_other | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.163214 | 0.460575 | 0.297360 | 182.190080 |
| s1 | opcua_other | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.123425 | 0.460575 | 0.337150 | 273.161844 |
| s1 | opcua_other | latency_mean_ms | extraction_v2 - extraction | 3 | 0.175106 | 0.460575 | 0.285468 | 163.025643 |
| s1 | opcua_other | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.163214 | 0.505983 | 0.342769 | 210.011533 |
| s1 | opcua_other | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.123425 | 0.505983 | 0.382558 | 309.952310 |
| s1 | opcua_other | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.460575 | 0.505983 | 0.045409 | 9.859118 |
| s1 | opcua_other | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.169039 | 0.214020 | 0.044982 | 26.610249 |
| s1 | opcua_other | latency_p95_ms | extraction - opcua_forward | 3 | 0.214020 | 0.229994 | 0.015974 | 7.463795 |
| s1 | opcua_other | latency_p95_ms | extraction - ip_forward | 3 | 0.169039 | 0.229994 | 0.060956 | 36.060179 |
| s1 | opcua_other | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.214020 | 0.709295 | 0.495275 | 231.414779 |
| s1 | opcua_other | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.169039 | 0.709295 | 0.540257 | 319.605078 |
| s1 | opcua_other | latency_p95_ms | extraction_v2 - extraction | 3 | 0.229994 | 0.709295 | 0.479301 | 208.396683 |
| s1 | opcua_other | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.214020 | 0.775735 | 0.561714 | 262.458225 |
| s1 | opcua_other | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.169039 | 0.775735 | 0.606696 | 358.909262 |
| s1 | opcua_other | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.709295 | 0.775735 | 0.066439 | 9.366947 |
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
| s1 | opcua_all_4840 | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.125512 | 0.155099 | 0.029587 | 23.572841 |
| s1 | opcua_all_4840 | latency_mean_ms | extraction - opcua_forward | 3 | 0.155099 | 0.171476 | 0.016377 | 10.559393 |
| s1 | opcua_all_4840 | latency_mean_ms | extraction - ip_forward | 3 | 0.125512 | 0.171476 | 0.045964 | 36.621382 |
| s1 | opcua_all_4840 | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.155099 | 0.480883 | 0.325785 | 210.050160 |
| s1 | opcua_all_4840 | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.125512 | 0.480883 | 0.355371 | 283.137792 |
| s1 | opcua_all_4840 | latency_mean_ms | extraction_v2 - extraction | 3 | 0.171476 | 0.480883 | 0.309407 | 180.437648 |
| s1 | opcua_all_4840 | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.155099 | 0.748127 | 0.593028 | 382.355588 |
| s1 | opcua_all_4840 | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.125512 | 0.748127 | 0.622615 | 496.060504 |
| s1 | opcua_all_4840 | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.480883 | 0.748127 | 0.267243 | 55.573404 |
| s1 | opcua_all_4840 | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.179291 | 0.214974 | 0.035683 | 19.902482 |
| s1 | opcua_all_4840 | latency_p95_ms | extraction - opcua_forward | 3 | 0.214974 | 0.266314 | 0.051339 | 23.881701 |
| s1 | opcua_all_4840 | latency_p95_ms | extraction - ip_forward | 3 | 0.179291 | 0.266314 | 0.087023 | 48.537234 |
| s1 | opcua_all_4840 | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.214974 | 0.755946 | 0.540972 | 251.645102 |
| s1 | opcua_all_4840 | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.179291 | 0.755946 | 0.576655 | 321.631206 |
| s1 | opcua_all_4840 | latency_p95_ms | extraction_v2 - extraction | 3 | 0.266314 | 0.755946 | 0.489632 | 183.855566 |
| s1 | opcua_all_4840 | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.214974 | 3.415346 | 3.200372 | 1488.724584 |
| s1 | opcua_all_4840 | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.179291 | 3.415346 | 3.236055 | 1804.920213 |
| s1 | opcua_all_4840 | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.755946 | 3.415346 | 2.659400 | 351.797729 |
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
