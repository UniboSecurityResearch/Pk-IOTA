# Maynard Overhead Report

- Generated at: `2026-11-11T05:29:10.677016+00:00`
- Input dir: `/root/lorenzino/Pk-IOTA/tests/TESTBEDS/maynard_overhead_20261029`
- TCP port: `8666`
- Capture units analyzed: `18`
- Capture units excluded (listed in failed_runs.txt): `0`
- Leading window ignored in every capture unit: `0.000000 s`

## Quality

| run | variants | status | reasons |
| --- | --- | --- | --- |
| 1 | extraction,extraction_v2,ip_forward,opcua_forward,sender_check,sender_check_v2 | pass | ok |
| 2 | extraction,extraction_v2,ip_forward,opcua_forward,sender_check,sender_check_v2 | pass | ok |
| 3 | extraction,extraction_v2,ip_forward,opcua_forward,sender_check,sender_check_v2 | pass | ok |

## Summary Deltas

| class | metric | delta | n_pairs | baseline | candidate | delta_abs | delta_pct |
| --- | --- | --- | --- | --- | --- | --- | --- |
| opcua_opn_cert | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.150712 | 0.188367 | 0.037654 | 24.984181 |
| opcua_opn_cert | latency_mean_ms | extraction - opcua_forward | 3 | 0.188367 | 0.308053 | 0.119686 | 63.538942 |
| opcua_opn_cert | latency_mean_ms | extraction - ip_forward | 3 | 0.150712 | 0.308053 | 0.157340 | 104.397806 |
| opcua_opn_cert | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.188367 | 0.550000 | 0.361633 | 191.983799 |
| opcua_opn_cert | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.150712 | 0.550000 | 0.399288 | 264.933558 |
| opcua_opn_cert | latency_mean_ms | extraction_v2 - extraction | 3 | 0.308053 | 0.550000 | 0.241947 | 78.540839 |
| opcua_opn_cert | latency_mean_ms | sender_check - opcua_forward | 3 | 0.188367 | 1.408760 | 1.220393 | 647.882035 |
| opcua_opn_cert | latency_mean_ms | sender_check - ip_forward | 3 | 0.150712 | 1.408760 | 1.258047 | 834.734233 |
| opcua_opn_cert | latency_mean_ms | sender_check - extraction_v2 | 3 | 0.550000 | 1.408760 | 0.858760 | 156.138196 |
| opcua_opn_cert | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.188367 | 3.215329 | 3.026962 | 1606.953000 |
| opcua_opn_cert | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.150712 | 3.215329 | 3.064617 | 2033.421219 |
| opcua_opn_cert | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.550000 | 3.215329 | 2.665329 | 484.605381 |
| opcua_opn_cert | latency_mean_ms | sender_check_v2 - sender_check | 3 | 1.408760 | 3.215329 | 1.806569 | 128.238267 |
| opcua_opn_cert | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.204961 | 0.243028 | 0.038067 | 18.573090 |
| opcua_opn_cert | latency_p95_ms | extraction - opcua_forward | 3 | 0.243028 | 0.338713 | 0.095685 | 39.372139 |
| opcua_opn_cert | latency_p95_ms | extraction - ip_forward | 3 | 0.204961 | 0.338713 | 0.133753 | 65.257852 |
| opcua_opn_cert | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.243028 | 0.609557 | 0.366529 | 150.817528 |
| opcua_opn_cert | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.204961 | 0.609557 | 0.404596 | 197.402094 |
| opcua_opn_cert | latency_p95_ms | extraction_v2 - extraction | 3 | 0.338713 | 0.609557 | 0.270844 | 79.962459 |
| opcua_opn_cert | latency_p95_ms | sender_check - opcua_forward | 3 | 0.243028 | 1.466036 | 1.223008 | 503.237410 |
| opcua_opn_cert | latency_p95_ms | sender_check - ip_forward | 3 | 0.204961 | 1.466036 | 1.261075 | 615.277239 |
| opcua_opn_cert | latency_p95_ms | sender_check - extraction_v2 | 3 | 0.609557 | 1.466036 | 0.856479 | 140.508475 |
| opcua_opn_cert | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.243028 | 4.467805 | 4.224777 | 1738.391105 |
| opcua_opn_cert | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.204961 | 4.467805 | 4.262845 | 2079.837146 |
| opcua_opn_cert | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.609557 | 4.467805 | 3.858248 | 632.959583 |
| opcua_opn_cert | latency_p95_ms | sender_check_v2 - sender_check | 3 | 1.466036 | 4.467805 | 3.001769 | 204.754161 |
| opcua_opn_cert | unmatched_ingress | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | sender_check - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | sender_check - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | sender_check - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | unmatched_ingress | sender_check_v2 - sender_check | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | sender_check - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | sender_check - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | sender_check - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_cert | drop_rate_pct | sender_check_v2 - sender_check | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.131345 | 0.193588 | 0.062243 | 47.389121 |
| opcua_opn_no_cert | latency_mean_ms | extraction - opcua_forward | 3 | 0.193588 | 0.246867 | 0.053279 | 27.521655 |
| opcua_opn_no_cert | latency_mean_ms | extraction - ip_forward | 3 | 0.131345 | 0.246867 | 0.115522 | 87.953047 |
| opcua_opn_no_cert | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.193588 | 0.497142 | 0.303555 | 156.804467 |
| opcua_opn_no_cert | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.131345 | 0.497142 | 0.365798 | 278.501845 |
| opcua_opn_no_cert | latency_mean_ms | extraction_v2 - extraction | 3 | 0.246867 | 0.497142 | 0.250276 | 101.381064 |
| opcua_opn_no_cert | latency_mean_ms | sender_check - opcua_forward | 3 | 0.193588 | 0.491603 | 0.298015 | 153.943101 |
| opcua_opn_no_cert | latency_mean_ms | sender_check - ip_forward | 3 | 0.131345 | 0.491603 | 0.360258 | 274.284504 |
| opcua_opn_no_cert | latency_mean_ms | sender_check - extraction_v2 | 3 | 0.497142 | 0.491603 | -0.005539 | -1.114219 |
| opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.193588 | 0.478578 | 0.284990 | 147.214582 |
| opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.131345 | 0.478578 | 0.347233 | 264.367399 |
| opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.497142 | 0.478578 | -0.018565 | -3.734314 |
| opcua_opn_no_cert | latency_mean_ms | sender_check_v2 - sender_check | 3 | 0.491603 | 0.478578 | -0.013026 | -2.649617 |
| opcua_opn_no_cert | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.177701 | 0.250419 | 0.072718 | 40.921288 |
| opcua_opn_no_cert | latency_p95_ms | extraction - opcua_forward | 3 | 0.250419 | 0.311295 | 0.060876 | 24.309743 |
| opcua_opn_no_cert | latency_p95_ms | extraction - ip_forward | 3 | 0.177701 | 0.311295 | 0.133594 | 75.178891 |
| opcua_opn_no_cert | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.250419 | 0.713348 | 0.462929 | 184.861949 |
| opcua_opn_no_cert | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.177701 | 0.713348 | 0.535647 | 301.431127 |
| opcua_opn_no_cert | latency_p95_ms | extraction_v2 - extraction | 3 | 0.311295 | 0.713348 | 0.402053 | 129.154966 |
| opcua_opn_no_cert | latency_p95_ms | sender_check - opcua_forward | 3 | 0.250419 | 0.598590 | 0.348171 | 139.035227 |
| opcua_opn_no_cert | latency_p95_ms | sender_check - ip_forward | 3 | 0.177701 | 0.598590 | 0.420888 | 236.851521 |
| opcua_opn_no_cert | latency_p95_ms | sender_check - extraction_v2 | 3 | 0.713348 | 0.598590 | -0.114759 | -16.087344 |
| opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.250419 | 0.541687 | 0.291268 | 116.312282 |
| opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.177701 | 0.541687 | 0.363986 | 204.830054 |
| opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.713348 | 0.541687 | -0.171661 | -24.064171 |
| opcua_opn_no_cert | latency_p95_ms | sender_check_v2 - sender_check | 3 | 0.598590 | 0.541687 | -0.056903 | -9.506107 |
| opcua_opn_no_cert | unmatched_ingress | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | sender_check - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | sender_check - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | sender_check - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | unmatched_ingress | sender_check_v2 - sender_check | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | sender_check - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | sender_check - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | sender_check - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_opn_no_cert | drop_rate_pct | sender_check_v2 - sender_check | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.176995 | 0.223683 | 0.046688 | 26.378109 |
| opcua_other | latency_mean_ms | extraction - opcua_forward | 3 | 0.223683 | 0.230200 | 0.006517 | 2.913463 |
| opcua_other | latency_mean_ms | extraction - ip_forward | 3 | 0.176995 | 0.230200 | 0.053205 | 30.060089 |
| opcua_other | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.223683 | 0.406742 | 0.183059 | 81.838382 |
| opcua_other | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.176995 | 0.406742 | 0.229747 | 129.803909 |
| opcua_other | latency_mean_ms | extraction_v2 - extraction | 3 | 0.230200 | 0.406742 | 0.176542 | 76.690567 |
| opcua_other | latency_mean_ms | sender_check - opcua_forward | 3 | 0.223683 | 0.404324 | 0.180640 | 80.757210 |
| opcua_other | latency_mean_ms | sender_check - ip_forward | 3 | 0.176995 | 0.404324 | 0.227328 | 128.437545 |
| opcua_other | latency_mean_ms | sender_check - extraction_v2 | 3 | 0.406742 | 0.404324 | -0.002418 | -0.594578 |
| opcua_other | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.223683 | 0.455462 | 0.231779 | 103.619048 |
| opcua_other | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.176995 | 0.455462 | 0.278467 | 157.329903 |
| opcua_other | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.406742 | 0.455462 | 0.048720 | 11.978036 |
| opcua_other | latency_mean_ms | sender_check_v2 - sender_check | 3 | 0.404324 | 0.455462 | 0.051138 | 12.647815 |
| opcua_other | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.256062 | 0.326236 | 0.070175 | 27.405338 |
| opcua_other | latency_p95_ms | extraction - opcua_forward | 3 | 0.326236 | 0.299056 | -0.027180 | -8.331303 |
| opcua_other | latency_p95_ms | extraction - ip_forward | 3 | 0.256062 | 0.299056 | 0.042995 | 16.790813 |
| opcua_other | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.326236 | 0.497262 | 0.171026 | 52.423873 |
| opcua_other | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.256062 | 0.497262 | 0.241200 | 94.196151 |
| opcua_other | latency_p95_ms | extraction_v2 - extraction | 3 | 0.299056 | 0.497262 | 0.198205 | 66.276907 |
| opcua_other | latency_p95_ms | sender_check - opcua_forward | 3 | 0.326236 | 0.523329 | 0.197093 | 60.414129 |
| opcua_other | latency_p95_ms | sender_check - ip_forward | 3 | 0.256062 | 0.523329 | 0.267267 | 104.376164 |
| opcua_other | latency_p95_ms | sender_check - extraction_v2 | 3 | 0.497262 | 0.523329 | 0.026067 | 5.242129 |
| opcua_other | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.326236 | 0.590642 | 0.264406 | 81.047503 |
| opcua_other | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.256062 | 0.590642 | 0.334581 | 130.664184 |
| opcua_other | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.497262 | 0.590642 | 0.093381 | 18.778968 |
| opcua_other | latency_p95_ms | sender_check_v2 - sender_check | 3 | 0.523329 | 0.590642 | 0.067314 | 12.862566 |
| opcua_other | unmatched_ingress | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | sender_check - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | sender_check - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | sender_check - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | unmatched_ingress | sender_check_v2 - sender_check | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | sender_check - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | sender_check - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | sender_check - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_other | drop_rate_pct | sender_check_v2 - sender_check | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | latency_mean_ms | opcua_forward - ip_forward | 3 | 0.176817 | 0.223521 | 0.046704 | 26.413836 |
| opcua_all_8666 | latency_mean_ms | extraction - opcua_forward | 3 | 0.223521 | 0.230435 | 0.006913 | 3.092857 |
| opcua_all_8666 | latency_mean_ms | extraction - ip_forward | 3 | 0.176817 | 0.230435 | 0.053617 | 30.323635 |
| opcua_all_8666 | latency_mean_ms | extraction_v2 - opcua_forward | 3 | 0.223521 | 0.407321 | 0.183800 | 82.229236 |
| opcua_all_8666 | latency_mean_ms | extraction_v2 - ip_forward | 3 | 0.176817 | 0.407321 | 0.230504 | 130.362969 |
| opcua_all_8666 | latency_mean_ms | extraction_v2 - extraction | 3 | 0.230435 | 0.407321 | 0.176887 | 76.762234 |
| opcua_all_8666 | latency_mean_ms | sender_check - opcua_forward | 3 | 0.223521 | 0.407029 | 0.183507 | 82.098425 |
| opcua_all_8666 | latency_mean_ms | sender_check - ip_forward | 3 | 0.176817 | 0.407029 | 0.230212 | 130.197605 |
| opcua_all_8666 | latency_mean_ms | sender_check - extraction_v2 | 3 | 0.407321 | 0.407029 | -0.000292 | -0.071784 |
| opcua_all_8666 | latency_mean_ms | sender_check_v2 - opcua_forward | 3 | 0.223521 | 0.462357 | 0.238836 | 106.851584 |
| opcua_all_8666 | latency_mean_ms | sender_check_v2 - ip_forward | 3 | 0.176817 | 0.462357 | 0.285540 | 161.489023 |
| opcua_all_8666 | latency_mean_ms | sender_check_v2 - extraction_v2 | 3 | 0.407321 | 0.462357 | 0.055036 | 13.511744 |
| opcua_all_8666 | latency_mean_ms | sender_check_v2 - sender_check | 3 | 0.407029 | 0.462357 | 0.055329 | 13.593286 |
| opcua_all_8666 | latency_p95_ms | opcua_forward - ip_forward | 3 | 0.255982 | 0.325759 | 0.069777 | 27.258615 |
| opcua_all_8666 | latency_p95_ms | extraction - opcua_forward | 3 | 0.325759 | 0.300328 | -0.025431 | -7.806782 |
| opcua_all_8666 | latency_p95_ms | extraction - ip_forward | 3 | 0.255982 | 0.300328 | 0.044346 | 17.323812 |
| opcua_all_8666 | latency_p95_ms | extraction_v2 - opcua_forward | 3 | 0.325759 | 0.499725 | 0.173966 | 53.403269 |
| opcua_all_8666 | latency_p95_ms | extraction_v2 - ip_forward | 3 | 0.255982 | 0.499725 | 0.243743 | 95.218876 |
| opcua_all_8666 | latency_p95_ms | extraction_v2 - extraction | 3 | 0.300328 | 0.499725 | 0.199397 | 66.393226 |
| opcua_all_8666 | latency_p95_ms | sender_check - opcua_forward | 3 | 0.325759 | 0.527779 | 0.202020 | 62.015126 |
| opcua_all_8666 | latency_p95_ms | sender_check - ip_forward | 3 | 0.255982 | 0.527779 | 0.271797 | 106.178206 |
| opcua_all_8666 | latency_p95_ms | sender_check - extraction_v2 | 3 | 0.499725 | 0.527779 | 0.028054 | 5.613868 |
| opcua_all_8666 | latency_p95_ms | sender_check_v2 - opcua_forward | 3 | 0.325759 | 0.592629 | 0.266870 | 81.922420 |
| opcua_all_8666 | latency_p95_ms | sender_check_v2 - ip_forward | 3 | 0.255982 | 0.592629 | 0.336647 | 131.511953 |
| opcua_all_8666 | latency_p95_ms | sender_check_v2 - extraction_v2 | 3 | 0.499725 | 0.592629 | 0.092904 | 18.590967 |
| opcua_all_8666 | latency_p95_ms | sender_check_v2 - sender_check | 3 | 0.527779 | 0.592629 | 0.064850 | 12.287306 |
| opcua_all_8666 | unmatched_ingress | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | sender_check - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | sender_check - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | sender_check - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | unmatched_ingress | sender_check_v2 - sender_check | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | opcua_forward - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | extraction - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | extraction - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | extraction_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | extraction_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | extraction_v2 - extraction | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | sender_check - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | sender_check - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | sender_check - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | sender_check_v2 - opcua_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | sender_check_v2 - ip_forward | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | sender_check_v2 - extraction_v2 | 3 | 0.000000 | 0.000000 | 0.000000 | nan |
| opcua_all_8666 | drop_rate_pct | sender_check_v2 - sender_check | 3 | 0.000000 | 0.000000 | 0.000000 | nan |

Artifacts:
- `per_run.csv`
- `summary.csv`
- `quality.csv`
- `report.md`
