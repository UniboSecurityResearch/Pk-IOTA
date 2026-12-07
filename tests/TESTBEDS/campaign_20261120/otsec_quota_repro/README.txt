OT-Security, extraction_v2 (RCE), 420 s, all TCP of the OpenPLC (10.11.0.21, s1 eth5).
before: P4 of 2026-11-20 (slot counted until its own FIN/RST or reuse).
after: P4 with the slot-accounting fix of 2026-11-23.
counters.log: non-zero src_slots buckets (3195 = 10.11.0.21) and pkiota_events every 30 s (27 = SRC_QUOTA).
