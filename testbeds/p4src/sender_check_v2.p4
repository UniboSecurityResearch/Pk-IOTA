/* -*- P4_16 -*- */
/* Pk-IOTA sender_check_v2: extraction_v2 plus the SenderCertificate check
   by serial number and byte-for-byte comparison of the leaf certificate
   with the blocks installed by the controller (also across TCP segments).
   Needs pkiota_v2_core.p4 in the same directory (or use flatten.sh). */
#define SENDER_BLOCKS
#include "pkiota_v2_core.p4"
