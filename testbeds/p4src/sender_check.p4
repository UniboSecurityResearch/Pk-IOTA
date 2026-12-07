/* -*- P4_16 -*- */
/* Pk-IOTA sender_check: extraction_v2 plus exact match of the
   SenderCertificate in sender_cert_table.
   Needs pkiota_v2_core.p4 in the same directory (or use flatten.sh). */
#define SENDER_CHECK
#include "pkiota_v2_core.p4"
