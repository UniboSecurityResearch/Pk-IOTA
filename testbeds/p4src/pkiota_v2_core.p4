/* -*- P4_16 -*- */
/*
 * Pk-IOTA data plane, fail-closed version (extraction_v2 / sender_check).
 *
 * Do not compile this file directly: use extraction_v2.p4 or sender_check.p4
 * (or flatten.sh to obtain a self-contained copy). See README.md for the
 * design, the control-plane interface and the reason codes of
 * MyIngress.pkiota_events.
 *
 * Differences from opcua_extraction.p4 (extraction, v1):
 *  - OPC UA is recognised on any TCP port by the message type in the payload;
 *  - 802.1Q, IPv4 options, IPv6 are parsed; TCP over IPv4 fragments, QinQ and
 *    IPv6 extension headers are dropped; lengths are computed on 32 bits;
 *  - every parser error or malformed length is a drop;
 *  - the OPC UA byte stream of each TCP direction is tracked from the SYN, so
 *    an OPN that is not at the start of a segment, or whose
 *    ReceiverCertificateThumbprint is in a later segment, is still checked;
 *  - a thumbprint that is not in thumbprint_table denies the whole direction.
 *
 * SENDER_CHECK (sender_check): the whole SenderCertificate must be in the
 * OPN segment and match sender_cert_table exactly.
 * SENDER_BLOCKS (sender_check_v2): the serialNumber of the leaf certificate
 * selects, in trusted_serial, the certificate installed by the controller;
 * the leaf is then compared byte for byte with its 256-byte blocks in
 * cert_block, also across TCP segments (one resubmission per block).
 */
#include <core.p4>
#include <v1model.p4>

#ifndef FLOW_SLOTS
#define FLOW_SLOTS 16384            /* slots per way, 2 ways */
#endif
#ifndef FLOW_IDLE_US
#define FLOW_IDLE_US 300000000      /* 300 s: a slot idle for longer can be reused */
#endif
#ifndef FLOW_EMBRYO_US
#define FLOW_EMBRYO_US 10000000     /* 10 s: a direction with a SYN and no payload yet can be reused */
#endif
#ifndef FLOW_HALF_US
#define FLOW_HALF_US 60000000       /* 60 s: a direction whose peer sent FIN can be reused (as the
                                       close_wait timeout of Linux conntrack) */
#endif
#ifndef SRC_BUCKETS
#define SRC_BUCKETS 4096            /* per-source slot counters (hashed source address) */
#endif
#ifndef THUMB_SLOTS
#define THUMB_SLOTS 16384           /* trusted receiver certificates (thumbprint_table) */
#endif
#ifndef LEGACY_SLOTS
#define LEGACY_SLOTS 1024           /* legacy endpoints (legacy_src / legacy_dst) */
#endif
#ifdef SENDER_CHECK
#define MAX_CERT_BYTES 2047         /* 7 x 256 B + 255 B: size of the certificate ladder */
#else
#define MAX_CERT_BYTES 16384
#endif
#define MAX_GAP_BITS 73728          /* 9216 B: largest payload offset skipped on resubmit */
#ifdef SENDER_BLOCKS
#define MAX_LEAF_BYTES 4096         /* leaf certificate: CERT_BLOCKS blocks of 256 B */
#define CERT_BLOCKS 16
#define CERT_SLOTS 16384            /* certificates in trusted_serial */
#define DER_HEAD_BYTES 36           /* longest DER prefix up to the end of serialNumber */
#define MAX_RESUBMITS 24            /* one per certificate block, plus thumbprint and message */
#else
#define MAX_RESUBMITS 2
#endif

const bit<32> FLOW_SLOTS_TOTAL = 2 * FLOW_SLOTS;

typedef bit<48> macAddr_t;

/* Flow states (per TCP direction) */
const bit<8> ST_EMPTY    = 0;
const bit<8> ST_TRACK    = 1;   /* OPC UA message boundaries tracked, no OPN verified yet */
const bit<8> ST_PENDING  = 2;   /* OPN seen, waiting for its receiver thumbprint */
const bit<8> ST_VERIFIED = 3;   /* OPN allowed: forward everything, re-check OPN at segment start */
const bit<8> ST_DENIED   = 4;   /* OPN denied: drop every segment with payload */
const bit<8> ST_NONOPC   = 5;   /* first payload was not OPC UA: forward everything */

const bit<8> FL_FIRST   = 1;    /* next boundary is the first payload byte of the direction */
const bit<8> FL_CLOSED  = 2;    /* FIN/RST of the direction, or RST of its peer: slot may be reused */
const bit<8> FL_COUNTED = 4;    /* the slot counts for its source address in src_slots */
const bit<8> FL_HALF    = 8;    /* the peer direction sent FIN: reusable after FLOW_HALF_US idle */

/* Message kinds found at the parsed boundary */
const bit<8> K_NONE = 0;
const bit<8> K_OPN  = 1;
const bit<8> K_CTRL = 2;        /* HEL, ACK, ERR, RHE */
const bit<8> K_MSG  = 3;        /* MSG, CLO */

/* Resubmission modes */
const bit<8> RS_NONE = 0;       /* first pass */
const bit<8> RS_MSG  = 1;       /* parse an OPC UA message header rs_skip bytes into the payload */
const bit<8> RS_WIN  = 2;       /* read rs_len thumbprint bytes rs_skip bytes into the payload */
#ifdef SENDER_BLOCKS
const bit<8> RS_CERT = 3;       /* read rs_clen leaf certificate bytes rs_skip bytes into the payload */
#endif

/* Reason codes: indexes of the counter MyIngress.pkiota_events */
const bit<8> EV_NONE               = 255;
const bit<8> EV_OPN_ALLOWED        = 0;
const bit<8> EV_OPN_DENIED         = 1;
const bit<8> EV_OPN_PENDING        = 2;
const bit<8> EV_MALFORMED          = 3;
const bit<8> EV_FRAGMENT           = 4;
const bit<8> EV_L3_UNSUPPORTED     = 5;
const bit<8> EV_FLOW_DENIED        = 6;
const bit<8> EV_OUT_OF_WINDOW      = 7;
const bit<8> EV_CTRL_INCOMPLETE    = 8;
const bit<8> EV_CERT_TOO_LARGE     = 9;
const bit<8> EV_NONE_ALLOWED       = 10;
const bit<8> EV_NONE_DROP          = 11;
const bit<8> EV_SIGN_ALLOWED       = 12;
const bit<8> EV_SIGN_DROP          = 13;
const bit<8> EV_SENDER_DENIED      = 14;
const bit<8> EV_SENDER_INCOMPLETE  = 15;
const bit<8> EV_UNTRACKED          = 16;
const bit<8> EV_FLOW_TABLE_FULL    = 17;
const bit<8> EV_RESUBMIT_LIMIT     = 18;
const bit<8> EV_UNEXPECTED_MSG     = 19;
const bit<8> EV_SRC_GUARD          = 20;
const bit<8> EV_SYN_WITH_DATA      = 21;
const bit<8> EV_RESUBMIT           = 22;
const bit<8> EV_NON_OPCUA          = 23;
const bit<8> EV_THUMB_LEN_INVALID  = 24;
const bit<8> EV_PENDING_UNTRACKED  = 25;
const bit<8> EV_SENDER_MISMATCH    = 26;
const bit<8> EV_SRC_QUOTA          = 27;
const bit<32> PKIOTA_EVENTS        = 32;

/* ------------------------------------------------------------------ */
/* Headers                                                             */
/* ------------------------------------------------------------------ */

header ethernet_t {
    macAddr_t dstAddr;
    macAddr_t srcAddr;
    bit<16>   etherType;
}

header vlan_t {
    bit<3>  pcp;
    bit<1>  dei;
    bit<12> vid;
    bit<16> etherType;
}

header ipv4_t {
    bit<4>  version;
    bit<4>  ihl;
    bit<8>  diffserv;
    bit<16> totalLen;
    bit<16> identification;
    bit<3>  flags;
    bit<13> fragOffset;
    bit<8>  ttl;
    bit<8>  protocol;
    bit<16> hdrChecksum;
    bit<32> srcAddr;
    bit<32> dstAddr;
}

header ipv4_opts_t {
    varbit<320> options;
}

header ipv6_t {
    bit<4>   version;
    bit<8>   trafficClass;
    bit<20>  flowLabel;
    bit<16>  payloadLen;
    bit<8>   nextHdr;
    bit<8>   hopLimit;
    bit<128> srcAddr;
    bit<128> dstAddr;
}

header tcp_t {
    bit<16> srcPort;
    bit<16> dstPort;
    bit<32> seqNo;
    bit<32> ackNo;
    bit<4>  dataOffset;
    bit<4>  reserved;
    bit<8>  flags;          /* CWR ECE URG ACK PSH RST SYN FIN */
    bit<16> window;
    bit<16> checksum;
    bit<16> urgentPtr;
}

header tcp_opts_t {
    varbit<320> options;
}

/* Payload bytes skipped on a resubmission (re-emitted unchanged) */
header gap_t {
    varbit<MAX_GAP_BITS> bytes;
}

header opcua_t {
    bit<24> messageType;
    bit<8>  isFinal;
    bit<32> messageSize;    /* little endian */
}

header opn_sec1_t {
    bit<32> secureChannelId;
    bit<32> securityPolicyUriLength;   /* little endian */
}

header opn_policy_t {
    varbit<2040> securityPolicyUri;    /* at most 255 bytes */
}

header opn_certlen_t {
    bit<32> senderCertificateLength;   /* little endian */
}

/* SenderCertificate skipped without inspection (extraction_v2) */
header cert_skip_t {
    varbit<MAX_GAP_BITS> bytes;
}

/* SenderCertificate ladder (sender_check): 256-byte chunks, then the
   remainder in descending powers of two. */
header cert256_t { bit<2048> v; }
header cert128_t { bit<1024> v; }
header cert64_t  { bit<512>  v; }
header cert32_t  { bit<256>  v; }
header cert16_t  { bit<128>  v; }
header cert8_t   { bit<64>   v; }
header cert4_t   { bit<32>   v; }
header cert2_t   { bit<16>   v; }
header cert1_t   { bit<8>    v; }

#ifdef SENDER_BLOCKS
/* DER prefix of the leaf certificate (sender_check_v2): Certificate and
   tbsCertificate SEQUENCE headers, version [0] { INTEGER 2 }, serialNumber */
header der_seq_t {
    bit<8>  tag;
    bit<8>  lenform;    /* 0x81: one length byte follows, 0x82: two */
}
header der_len1_t { bit<8>  len; }
header der_len2_t { bit<16> len; }
header der_ver_t  { bit<40> v; }
header der_int_t {
    bit<8>  tag;
    bit<8>  len;
}
#endif

/* ReceiverCertificateThumbprint ByteString (length + SHA-1) */
header opn_thumb_t {
    bit<32>  receiverCertificateThumbprintLength;   /* little endian */
    bit<160> receiverCertificateThumbprint;
}

/* Partial thumbprint field (fewer than 24 bytes in this segment) */
header tb16_t { bit<128> v; }
header tb8_t  { bit<64>  v; }
header tb4_t  { bit<32>  v; }
header tb2_t  { bit<16>  v; }
header tb1_t  { bit<8>   v; }

struct metadata {
    /* preserved across resubmit_preserving_field_list(1) */
    @field_list(1) bit<8>  rs_mode;
    @field_list(1) bit<16> rs_skip;
    @field_list(1) bit<8>  rs_len;
    @field_list(1) bit<8>  rs_count;

    /* policy knobs (tables pkiota_policy, pkiota_flow_policy,
       pkiota_flow_limits, legacy_src, legacy_dst) */
    bit<1>   allow_none;
    bit<1>   allow_sign;
    bit<1>   allow_untracked;
    bit<1>   guard_drop;
    bit<16>  src_quota;      /* flow slots a source address may hold */
    bit<32>  sbucket;        /* its counter in src_slots */

    /* L3/L4 */
    bit<1>   l3_drop;
    bit<8>   l3_reason;
    bit<1>   l4_bad;
    bit<32>  l4_len;
    bit<32>  payload_len;
    bit<128> k_src;          /* IPv4 as ::ffff:a.b.c.d */
    bit<128> k_dst;
    bit<32>  k_ports;        /* srcPort ++ dstPort */
    bit<32>  idx0;
    bit<32>  idx1;

    /* OPC UA message parsed at offset msg_off of the payload */
    bit<32>  cur;
    bit<8>   opc_kind;
    bit<32>  msg_off;
    bit<32>  msg_size;
    bit<1>   opn_bad;
    bit<1>   cert_null;
    bit<1>   cert_too_large;
    bit<1>   cert_incomplete;
    bit<32>  thumb_off;      /* payload offset of the thumbprint ByteString */
    bit<8>   thumb_have;     /* bytes of it parsed in this pass (0..24) */
    bit<192> thumb_bits;     /* those bytes, right aligned */

    /* thumbprint_table key */
    bit<160> thumbprint;

    /* sender_cert_table key */
    bit<16>   cert_len;
    bit<2048> c256_0;
    bit<2048> c256_1;
    bit<2048> c256_2;
    bit<2048> c256_3;
    bit<2048> c256_4;
    bit<2048> c256_5;
    bit<2048> c256_6;
    bit<1024> c128;
    bit<512>  c64;
    bit<256>  c32;
    bit<128>  c16;
    bit<64>   c8;
    bit<32>   c4;
    bit<16>   c2;
    bit<8>    c1;

#ifdef SENDER_BLOCKS
    @field_list(1) bit<16> rs_clen;    /* RS_CERT: leaf bytes to read (1..256) */
    bit<1>    der_bad;
    bit<1>    der_incomplete;
    bit<32>   cert_off;       /* payload offset of the leaf certificate */
    bit<16>   leaf_len;       /* from its DER header */
    bit<8>    serial_len;     /* trusted_serial key */
    bit<168>  serial;         /* serialNumber content, right aligned */
    bit<2048> chunk;          /* RS_CERT: the bytes read, right aligned */
    bit<32>   ts_id;          /* trusted_serial: certificate id ... */
    bit<16>   ts_len;         /* ... and leaf length */
    bit<32>   blk_id;         /* cert_block key */
    bit<8>    blk_idx;
    bit<2048> blk_data;       /* cert_block: the block, right aligned */
#endif
}

struct headers {
    ethernet_t     ethernet;
    vlan_t         vlan;
    ipv4_t         ipv4;
    ipv4_opts_t    ipv4_opts;
    ipv6_t         ipv6;
    tcp_t          tcp;
    tcp_opts_t     tcp_opts;
    gap_t          gap;
    opcua_t        opcua;
    opn_sec1_t     opn_sec1;
    opn_policy_t   opn_policy;
    opn_certlen_t  opn_certlen;
    cert_skip_t    cert_skip;
    cert256_t[7]   cert256;
    cert128_t      cert128;
    cert64_t       cert64;
    cert32_t       cert32;
    cert16_t       cert16;
    cert8_t        cert8;
    cert4_t        cert4;
    cert2_t        cert2;
    cert1_t        cert1;
#ifdef SENDER_BLOCKS
    der_seq_t      leaf_seq;
    der_len1_t     leaf_l1;
    der_len2_t     leaf_l2;
    der_seq_t      tbs_seq;
    der_len1_t     tbs_l1;
    der_len2_t     tbs_l2;
    der_ver_t      der_ver;
    der_int_t      ser_hdr;
    tb16_t         sr16;
    tb8_t          sr8;
    tb4_t          sr4;
    tb2_t          sr2;
    tb1_t          sr1;
    cert256_t      ck256;
    cert128_t      ck128;
    cert64_t       ck64;
    cert32_t       ck32;
    cert16_t       ck16;
    cert8_t        ck8;
    cert4_t        ck4;
    cert2_t        ck2;
    cert1_t        ck1;
#endif
    opn_thumb_t    thumb;
    tb16_t         tb16;
    tb8_t          tb8;
    tb4_t          tb4;
    tb2_t          tb2;
    tb1_t          tb1;
}

/* ------------------------------------------------------------------ */
/* Parser                                                              */
/* ------------------------------------------------------------------ */

parser MyParser(packet_in packet,
                out headers hdr,
                inout metadata meta,
                inout standard_metadata_t standard_metadata) {

    bit<32> rem;        /* payload bytes after the parse position */
    bit<32> hlen;
    bit<32> plen;       /* SecurityPolicyUri length */
    bit<32> clen;       /* SenderCertificate length */
    bit<8>  tl;         /* thumbprint bytes to read with the tb* ladder */
#ifdef SENDER_CHECK
    bit<8>  cq;         /* 256-byte certificate chunks still to read */
    bit<8>  cr;         /* certificate remainder (< 256 bytes) */
#endif
#ifdef SENDER_BLOCKS
    bit<16> cn;         /* leaf bytes to read with the ck* ladder */
#endif

    state start {
        transition parse_ethernet;
    }

    state parse_ethernet {
        packet.extract(hdr.ethernet);
        transition select(hdr.ethernet.etherType) {
            0x0800: parse_ipv4;
            0x86DD: parse_ipv6;
            0x8100: parse_vlan;
            0x88A8: l3_unsupported;
            0x9100: l3_unsupported;
            default: accept;
        }
    }

    state parse_vlan {
        packet.extract(hdr.vlan);
        transition select(hdr.vlan.etherType) {
            0x0800: parse_ipv4;
            0x86DD: parse_ipv6;
            0x8100: l3_unsupported;
            0x88A8: l3_unsupported;
            0x9100: l3_unsupported;
            default: accept;
        }
    }

    state l3_unsupported {
        meta.l3_drop = 1;
        meta.l3_reason = EV_L3_UNSUPPORTED;
        transition accept;
    }

    state l3_malformed {
        meta.l3_drop = 1;
        meta.l3_reason = EV_MALFORMED;
        transition accept;
    }

    state parse_ipv4 {
        packet.extract(hdr.ipv4);
        meta.k_src = 0x00000000000000000000ffff00000000 | (bit<128>)hdr.ipv4.srcAddr;
        meta.k_dst = 0x00000000000000000000ffff00000000 | (bit<128>)hdr.ipv4.dstAddr;
        hlen = (bit<32>)hdr.ipv4.ihl << 2;
        transition select(hdr.ipv4.ihl) {
            0: l3_malformed;
            1: l3_malformed;
            2: l3_malformed;
            3: l3_malformed;
            4: l3_malformed;
            5: parse_ipv4_len;
            default: parse_ipv4_opts;
        }
    }

    state parse_ipv4_opts {
        packet.extract(hdr.ipv4_opts, ((bit<32>)hdr.ipv4.ihl - 5) << 5);
        transition parse_ipv4_len;
    }

    state parse_ipv4_len {
        meta.l4_len = (bit<32>)hdr.ipv4.totalLen - hlen;
        transition select((bit<32>)hdr.ipv4.totalLen < hlen, hdr.ipv4.protocol,
                          hdr.ipv4.flags[0:0], hdr.ipv4.fragOffset) {
            (true, _, _, _): l3_malformed;
            (false, 6, 0, 0): parse_tcp;
            (false, 6, _, _): ipv4_fragment;
            default: accept;
        }
    }

    state ipv4_fragment {
        meta.l3_drop = 1;
        meta.l3_reason = EV_FRAGMENT;
        transition accept;
    }

    state parse_ipv6 {
        packet.extract(hdr.ipv6);
        meta.k_src = hdr.ipv6.srcAddr;
        meta.k_dst = hdr.ipv6.dstAddr;
        meta.l4_len = (bit<32>)hdr.ipv6.payloadLen;
        transition select(hdr.ipv6.nextHdr) {
            6: parse_tcp;
            0: l3_unsupported;      /* hop-by-hop */
            43: l3_unsupported;     /* routing */
            44: l3_unsupported;     /* fragment */
            51: l3_unsupported;     /* AH */
            60: l3_unsupported;     /* destination options */
            135: l3_unsupported;
            139: l3_unsupported;
            140: l3_unsupported;
            253: l3_unsupported;
            254: l3_unsupported;
            default: accept;
        }
    }

    state parse_tcp {
        packet.extract(hdr.tcp);
        meta.k_ports = hdr.tcp.srcPort ++ hdr.tcp.dstPort;
        hlen = (bit<32>)hdr.tcp.dataOffset << 2;
        transition select(hdr.tcp.dataOffset < 5, meta.l4_len < hlen) {
            (false, false): parse_tcp_len;
            default: l4_malformed;
        }
    }

    state l4_malformed {
        meta.l4_bad = 1;
        transition accept;
    }

    state parse_tcp_len {
        meta.payload_len = meta.l4_len - hlen;
        rem = meta.payload_len;
        transition select(hdr.tcp.dataOffset) {
            5: after_tcp;
            default: parse_tcp_opts;
        }
    }

    state parse_tcp_opts {
        packet.extract(hdr.tcp_opts, ((bit<32>)hdr.tcp.dataOffset - 5) << 5);
        transition after_tcp;
    }

    state after_tcp {
        transition select(meta.rs_mode) {
            RS_MSG: rs_msg;
            RS_WIN: rs_win;
#ifdef SENDER_BLOCKS
            RS_CERT: rs_cert;
#endif
            RS_NONE: classify;
            default: classify;
        }
    }

    /* Resubmitted packet: skip rs_skip payload bytes (the ingress ensures
       rs_skip < payload_len), then parse a message header or read the
       missing thumbprint bytes. */
    state rs_msg {
        transition select(meta.rs_skip) {
            0: classify;
            default: rs_msg_gap;
        }
    }

    state rs_msg_gap {
        packet.extract(hdr.gap, (bit<32>)meta.rs_skip << 3);
        meta.cur = (bit<32>)meta.rs_skip;
        rem = rem - (bit<32>)meta.rs_skip;
        transition classify;
    }

    state rs_win {
        tl = meta.rs_len;
        transition select(meta.rs_skip) {
            0: tb_16;
            default: rs_win_gap;
        }
    }

    state rs_win_gap {
        packet.extract(hdr.gap, (bit<32>)meta.rs_skip << 3);
        transition tb_16;
    }

#ifdef SENDER_BLOCKS
    /* Resubmitted packet: read rs_clen (1..256) leaf certificate bytes,
       which never cross a 256-byte block of the certificate, rs_skip bytes
       into the payload (the ingress ensures they are in this segment). */
    state rs_cert {
        cn = meta.rs_clen;
        transition select(meta.rs_skip) {
            0: ck_256;
            default: rs_cert_gap;
        }
    }

    state rs_cert_gap {
        packet.extract(hdr.gap, (bit<32>)meta.rs_skip << 3);
        transition ck_256;
    }

    /* the pieces are assembled into meta.chunk by the ingress */
    state ck_256 { transition select(cn[8:8]) { 1: ck_256_x; default: ck_128; } }
    state ck_256_x { packet.extract(hdr.ck256); transition accept; }
    state ck_128 { transition select(cn[7:7]) { 1: ck_128_x; default: ck_64; } }
    state ck_128_x { packet.extract(hdr.ck128); transition ck_64; }
    state ck_64 { transition select(cn[6:6]) { 1: ck_64_x; default: ck_32; } }
    state ck_64_x { packet.extract(hdr.ck64); transition ck_32; }
    state ck_32 { transition select(cn[5:5]) { 1: ck_32_x; default: ck_16; } }
    state ck_32_x { packet.extract(hdr.ck32); transition ck_16; }
    state ck_16 { transition select(cn[4:4]) { 1: ck_16_x; default: ck_8; } }
    state ck_16_x { packet.extract(hdr.ck16); transition ck_8; }
    state ck_8 { transition select(cn[3:3]) { 1: ck_8_x; default: ck_4; } }
    state ck_8_x { packet.extract(hdr.ck8); transition ck_4; }
    state ck_4 { transition select(cn[2:2]) { 1: ck_4_x; default: ck_2; } }
    state ck_4_x { packet.extract(hdr.ck4); transition ck_2; }
    state ck_2 { transition select(cn[1:1]) { 1: ck_2_x; default: ck_1; } }
    state ck_2_x { packet.extract(hdr.ck2); transition ck_1; }
    state ck_1 { transition select(cn[0:0]) { 1: ck_1_x; default: accept; } }
    state ck_1_x { packet.extract(hdr.ck1); transition accept; }
#endif

    /* OPC UA message at payload offset cur */
    state classify {
        meta.msg_off = meta.cur;
        transition select(rem < 8) {
            true: accept;
            false: classify_type;
        }
    }

    state classify_type {
        transition select(packet.lookahead<bit<24>>()) {
            0x4F504E: parse_opn;        /* OPN */
            0x48454C: parse_ctrl;       /* HEL */
            0x41434B: parse_ctrl;       /* ACK */
            0x455252: parse_ctrl;       /* ERR */
            0x524845: parse_ctrl;       /* RHE */
            0x4D5347: parse_msg;        /* MSG */
            0x434C4F: parse_msg;        /* CLO */
            default: accept;
        }
    }

    state parse_ctrl {
        packet.extract(hdr.opcua);
        meta.opc_kind = K_CTRL;
        meta.msg_size = hdr.opcua.messageSize[7:0] ++ hdr.opcua.messageSize[15:8] ++
                        hdr.opcua.messageSize[23:16] ++ hdr.opcua.messageSize[31:24];
        transition accept;
    }

    state parse_msg {
        packet.extract(hdr.opcua);
        meta.opc_kind = K_MSG;
        meta.msg_size = hdr.opcua.messageSize[7:0] ++ hdr.opcua.messageSize[15:8] ++
                        hdr.opcua.messageSize[23:16] ++ hdr.opcua.messageSize[31:24];
        transition accept;
    }

    state parse_opn {
        packet.extract(hdr.opcua);
        meta.opc_kind = K_OPN;
        meta.msg_size = hdr.opcua.messageSize[7:0] ++ hdr.opcua.messageSize[15:8] ++
                        hdr.opcua.messageSize[23:16] ++ hdr.opcua.messageSize[31:24];
        rem = rem - 8;
        /* an OPN is always a single final chunk; its security header
           (channel id + policy length) must be in this segment */
        transition select(hdr.opcua.isFinal, rem < 8) {
            (0x46, false): parse_opn_sec1;
            default: opn_bad;
        }
    }

    state opn_bad {
        meta.opn_bad = 1;
        transition accept;
    }

    state parse_opn_sec1 {
        packet.extract(hdr.opn_sec1);
        rem = rem - 8;
        plen = hdr.opn_sec1.securityPolicyUriLength[7:0] ++ hdr.opn_sec1.securityPolicyUriLength[15:8] ++
               hdr.opn_sec1.securityPolicyUriLength[23:16] ++ hdr.opn_sec1.securityPolicyUriLength[31:24];
        /* null (-1) or longer than 255 bytes: malformed; policy URI and
           certificate length must be in this segment */
        transition select(plen > 255) {
            true: opn_bad;
            false: parse_opn_policy_room;
        }
    }

    state parse_opn_policy_room {
        transition select(rem < plen + 4) {
            true: opn_bad;
            false: parse_opn_policy;
        }
    }

    state parse_opn_policy {
        transition select(plen) {
            0: parse_opn_certlen;
            default: parse_opn_policy_uri;
        }
    }

    state parse_opn_policy_uri {
        packet.extract(hdr.opn_policy, plen << 3);
        transition parse_opn_certlen;
    }

    state parse_opn_certlen {
        packet.extract(hdr.opn_certlen);
        rem = rem - plen - 4;
        clen = hdr.opn_certlen.senderCertificateLength[7:0] ++ hdr.opn_certlen.senderCertificateLength[15:8] ++
               hdr.opn_certlen.senderCertificateLength[23:16] ++ hdr.opn_certlen.senderCertificateLength[31:24];
        meta.thumb_off = meta.cur + 16 + plen + 4 + clen;
        transition select(clen) {
            0xFFFFFFFF: opn_cert_null;
            default: parse_opn_cert_size;
        }
    }

    state opn_cert_null {
        meta.cert_null = 1;
        transition accept;
    }

    state parse_opn_cert_size {
        transition select(clen > MAX_CERT_BYTES) {
            true: opn_cert_too_large;
            false: parse_opn_cert;
        }
    }

    state opn_cert_too_large {
        meta.cert_too_large = 1;
        transition accept;
    }

#ifdef SENDER_CHECK
    /* The whole SenderCertificate must be in this segment. */
    state parse_opn_cert {
        meta.cert_len = (bit<16>)clen;
        cq = (bit<8>)(clen >> 8);
        cr = (bit<8>)clen;
        transition select(rem < clen) {
            true: opn_cert_incomplete;
            false: cert_256;
        }
    }

    state opn_cert_incomplete {
        meta.cert_incomplete = 1;
        transition accept;
    }

    state cert_256 {
        transition select(cq) {
            0: cert_128;
            default: cert_256_x;
        }
    }

    state cert_256_x {
        packet.extract(hdr.cert256.next);
        cq = cq - 1;
        transition cert_256;
    }

    state cert_128 { transition select(cr[7:7]) { 1: cert_128_x; default: cert_64; } }
    state cert_128_x { packet.extract(hdr.cert128); transition cert_64; }
    state cert_64 { transition select(cr[6:6]) { 1: cert_64_x; default: cert_32; } }
    state cert_64_x { packet.extract(hdr.cert64); transition cert_32; }
    state cert_32 { transition select(cr[5:5]) { 1: cert_32_x; default: cert_16; } }
    state cert_32_x { packet.extract(hdr.cert32); transition cert_16; }
    state cert_16 { transition select(cr[4:4]) { 1: cert_16_x; default: cert_8; } }
    state cert_16_x { packet.extract(hdr.cert16); transition cert_8; }
    state cert_8 { transition select(cr[3:3]) { 1: cert_8_x; default: cert_4; } }
    state cert_8_x { packet.extract(hdr.cert8); transition cert_4; }
    state cert_4 { transition select(cr[2:2]) { 1: cert_4_x; default: cert_2; } }
    state cert_4_x { packet.extract(hdr.cert4); transition cert_2; }
    state cert_2 { transition select(cr[1:1]) { 1: cert_2_x; default: cert_1; } }
    state cert_2_x { packet.extract(hdr.cert2); transition cert_1; }
    state cert_1 { transition select(cr[0:0]) { 1: cert_1_x; default: parse_opn_after_cert; } }
    state cert_1_x { packet.extract(hdr.cert1); transition parse_opn_after_cert; }
#elif defined(SENDER_BLOCKS)
    /* The DER prefix of the leaf certificate, up to its serialNumber, must
       be in this segment. The thumbprint is read later (RS_WIN), once every
       leaf byte before it has been compared (RS_CERT). Bytes after the leaf
       in the ByteString (the CA chain, OPC UA Part 6) are not inspected. */
    state parse_opn_cert {
        meta.cert_len = (bit<16>)clen;
        meta.cert_off = meta.cur + 16 + plen + 4;
        transition select(clen < DER_HEAD_BYTES, rem < DER_HEAD_BYTES) {
            (true, _): opn_der_bad;
            (false, true): opn_der_incomplete;
            default: parse_leaf_seq;
        }
    }

    state opn_der_bad {
        meta.der_bad = 1;
        transition accept;
    }

    state opn_der_incomplete {
        meta.der_incomplete = 1;
        transition accept;
    }

    state parse_leaf_seq {
        packet.extract(hdr.leaf_seq);
        transition select(hdr.leaf_seq.tag, hdr.leaf_seq.lenform) {
            (0x30, 0x82): parse_leaf_l2;
            (0x30, 0x81): parse_leaf_l1;
            default: opn_der_bad;
        }
    }

    state parse_leaf_l2 {
        packet.extract(hdr.leaf_l2);
        meta.leaf_len = hdr.leaf_l2.len + 4;
        transition parse_tbs_seq;
    }

    state parse_leaf_l1 {
        packet.extract(hdr.leaf_l1);
        meta.leaf_len = (bit<16>)hdr.leaf_l1.len + 3;
        transition parse_tbs_seq;
    }

    state parse_tbs_seq {
        packet.extract(hdr.tbs_seq);
        transition select(hdr.tbs_seq.tag, hdr.tbs_seq.lenform) {
            (0x30, 0x82): parse_tbs_l2;
            (0x30, 0x81): parse_tbs_l1;
            default: opn_der_bad;
        }
    }

    state parse_tbs_l2 {
        packet.extract(hdr.tbs_l2);
        transition parse_der_serial;
    }

    state parse_tbs_l1 {
        packet.extract(hdr.tbs_l1);
        transition parse_der_serial;
    }

    /* version must be v3 (OPC UA application instance certificates) */
    state parse_der_serial {
        packet.extract(hdr.der_ver);
        packet.extract(hdr.ser_hdr);
        transition select(hdr.der_ver.v, hdr.ser_hdr.tag, hdr.ser_hdr.len) {
            (0xA003020102, 0x02, 0): opn_der_bad;
            (0xA003020102, 0x02, _): parse_serial_len;
            default: opn_der_bad;
        }
    }

    /* RFC 5280: at most 20 content octets (21 with the sign byte) */
    state parse_serial_len {
        transition select(hdr.ser_hdr.len > 21) {
            true: opn_der_bad;
            false: parse_serial;
        }
    }

    state parse_serial {
        meta.serial_len = hdr.ser_hdr.len;
        tl = hdr.ser_hdr.len;
        transition sr_16;
    }

    state sr_16 { transition select(tl[4:4]) { 1: sr_16_x; default: sr_8; } }
    state sr_16_x {
        packet.extract(hdr.sr16);
        meta.serial = (bit<168>)hdr.sr16.v;
        transition sr_8;
    }
    state sr_8 { transition select(tl[3:3]) { 1: sr_8_x; default: sr_4; } }
    state sr_8_x {
        packet.extract(hdr.sr8);
        meta.serial = (meta.serial << 64) | (bit<168>)hdr.sr8.v;
        transition sr_4;
    }
    state sr_4 { transition select(tl[2:2]) { 1: sr_4_x; default: sr_2; } }
    state sr_4_x {
        packet.extract(hdr.sr4);
        meta.serial = (meta.serial << 32) | (bit<168>)hdr.sr4.v;
        transition sr_2;
    }
    state sr_2 { transition select(tl[1:1]) { 1: sr_2_x; default: sr_1; } }
    state sr_2_x {
        packet.extract(hdr.sr2);
        meta.serial = (meta.serial << 16) | (bit<168>)hdr.sr2.v;
        transition sr_1;
    }
    state sr_1 { transition select(tl[0:0]) { 1: sr_1_x; default: accept; } }
    state sr_1_x {
        packet.extract(hdr.sr1);
        meta.serial = (meta.serial << 8) | (bit<168>)hdr.sr1.v;
        transition accept;
    }
#else
    /* The certificate is skipped only if it is entirely in this segment;
       otherwise the thumbprint is in a later segment (thumb_have = 0). */
    state parse_opn_cert {
        meta.cert_len = (bit<16>)clen;
        transition select(rem < clen, clen) {
            (true, _): accept;
            (false, 0): parse_opn_after_cert;
            default: parse_opn_cert_skip;
        }
    }

    state parse_opn_cert_skip {
        packet.extract(hdr.cert_skip, clen << 3);
        transition parse_opn_after_cert;
    }
#endif

    state parse_opn_after_cert {
        rem = rem - clen;
        transition select(rem < 24) {
            false: parse_opn_thumb;
            true: parse_opn_thumb_part;
        }
    }

    state parse_opn_thumb {
        packet.extract(hdr.thumb);
        meta.thumb_have = 24;
        meta.thumb_bits = hdr.thumb.receiverCertificateThumbprintLength ++ hdr.thumb.receiverCertificateThumbprint;
        transition accept;
    }

    state parse_opn_thumb_part {
        tl = (bit<8>)rem;
        transition tb_16;
    }

    /* Read tl (< 32) thumbprint bytes, appending them to thumb_bits. */
    state tb_16 { transition select(tl[4:4]) { 1: tb_16_x; default: tb_8; } }
    state tb_16_x {
        packet.extract(hdr.tb16);
        meta.thumb_bits = (meta.thumb_bits << 128) | (bit<192>)hdr.tb16.v;
        transition tb_8;
    }
    state tb_8 { transition select(tl[3:3]) { 1: tb_8_x; default: tb_4; } }
    state tb_8_x {
        packet.extract(hdr.tb8);
        meta.thumb_bits = (meta.thumb_bits << 64) | (bit<192>)hdr.tb8.v;
        transition tb_4;
    }
    state tb_4 { transition select(tl[2:2]) { 1: tb_4_x; default: tb_2; } }
    state tb_4_x {
        packet.extract(hdr.tb4);
        meta.thumb_bits = (meta.thumb_bits << 32) | (bit<192>)hdr.tb4.v;
        transition tb_2;
    }
    state tb_2 { transition select(tl[1:1]) { 1: tb_2_x; default: tb_1; } }
    state tb_2_x {
        packet.extract(hdr.tb2);
        meta.thumb_bits = (meta.thumb_bits << 16) | (bit<192>)hdr.tb2.v;
        transition tb_1;
    }
    state tb_1 { transition select(tl[0:0]) { 1: tb_1_x; default: tb_done; } }
    state tb_1_x {
        packet.extract(hdr.tb1);
        meta.thumb_bits = (meta.thumb_bits << 8) | (bit<192>)hdr.tb1.v;
        transition tb_done;
    }
    state tb_done {
        meta.thumb_have = tl;
        transition accept;
    }
}

/* ------------------------------------------------------------------ */
/* Checksum verification                                               */
/* ------------------------------------------------------------------ */

control MyVerifyChecksum(inout headers hdr, inout metadata meta) {
    apply { }
}

/* ------------------------------------------------------------------ */
/* Ingress                                                             */
/* ------------------------------------------------------------------ */

control MyIngress(inout headers hdr,
                  inout metadata meta,
                  inout standard_metadata_t standard_metadata) {

    counter(PKIOTA_EVENTS, CounterType.packets) pkiota_events;

    register<bit<128>>(FLOW_SLOTS_TOTAL) flow_src;
    register<bit<128>>(FLOW_SLOTS_TOTAL) flow_dst;
    register<bit<32>>(FLOW_SLOTS_TOTAL)  flow_ports;
    register<bit<8>>(FLOW_SLOTS_TOTAL)   flow_state;
    register<bit<8>>(FLOW_SLOTS_TOTAL)   flow_flags;
    register<bit<32>>(FLOW_SLOTS_TOTAL)  flow_next;
    register<bit<32>>(FLOW_SLOTS_TOTAL)  flow_thumb_seq;
    register<bit<8>>(FLOW_SLOTS_TOTAL)   flow_thumb_have;
    register<bit<192>>(FLOW_SLOTS_TOTAL) flow_thumb_part;
    register<bit<48>>(FLOW_SLOTS_TOTAL)  flow_ts;
    /* slots held per source address (hash of the address): the number of
       slots with FL_COUNTED. A slot counts while its direction is live; it
       stops counting when it is closed, reused, or found expired by the
       sweep below, and counts again (within the quota) if its direction
       sends again after expiring. */
    register<bit<16>>(SRC_BUCKETS)       src_slots;
    /* next slot visited by the sweep of expired slots */
    register<bit<32>>(1)                 sweep_ptr;
#ifdef SENDER_BLOCKS
    /* leaf certificate being compared (sender_check_v2) */
    register<bit<32>>(FLOW_SLOTS_TOTAL)  flow_cert_id;
    register<bit<32>>(FLOW_SLOTS_TOTAL)  flow_cert_seq;    /* seq of its first byte */
    register<bit<16>>(FLOW_SLOTS_TOTAL)  flow_cert_len;    /* 0: none */
    register<bit<32>>(FLOW_SLOTS_TOTAL)  flow_cert_next;   /* seq of the first byte not yet compared */
#endif

    action drop() {
        mark_to_drop(standard_metadata);
    }

    action forward_to_port(bit<9> egress_port) {
        standard_metadata.egress_spec = egress_port;
    }

    action set_policy(bit<1> allow_none, bit<1> allow_sign) {
        meta.allow_none = allow_none;
        meta.allow_sign = allow_sign;
    }

    action set_flow_policy(bit<1> allow_untracked) {
        meta.allow_untracked = allow_untracked;
    }

    action set_flow_limits(bit<16> src_quota) {
        meta.src_quota = src_quota;
    }

    /* A legacy endpoint (one that cannot use Sign&Encrypt) also accepts
       the policies allowed here, whatever pkiota_policy says. */
    action set_legacy(bit<1> allow_none, bit<1> allow_sign) {
        meta.allow_none = meta.allow_none | allow_none;
        meta.allow_sign = meta.allow_sign | allow_sign;
    }

    action guard_pass() { }

    action guard_drop() {
        meta.guard_drop = 1;
    }

    table dmac_forward {
        key = {
            hdr.ethernet.dstAddr : exact;
        }
        actions = {
            forward_to_port;
            drop;
        }
        size = 256;
        default_action = drop;
    }

    /* Same control-plane name as the key of opcua_extraction.p4, so the
       existing table_add scripts and the controller work unchanged. */
    table thumbprint_table {
        key = {
            meta.thumbprint : exact @name("hdr.opcua_security_hdr_thumb.receiverCertificateThumbprint");
        }
        actions = {
            NoAction;
            drop;
        }
        size = THUMB_SLOTS;
        default_action = drop;
    }

    /* SecurityPolicy None (null SenderCertificate) and Sign mode (null
       ReceiverCertificateThumbprint). */
    table pkiota_policy {
        actions = {
            set_policy;
        }
        size = 1;
        default_action = set_policy(1, 0);
    }

    /* Payload segments of TCP flows whose SYN the switch did not see. */
    table pkiota_flow_policy {
        actions = {
            set_flow_policy;
        }
        size = 1;
        default_action = set_flow_policy(0);
    }

    /* Flow-table exhaustion: the slots one source address may hold. With
       src_guard in strict mode (no spoofing), an adversary holds at most
       this many of the 2 x FLOW_SLOTS slots. */
    table pkiota_flow_limits {
        actions = {
            set_flow_limits;
        }
        size = 1;
        default_action = set_flow_limits(1024);
    }

    /* Per-endpoint exceptions for legacy devices, by address (IPv4 as
       ::ffff:a.b.c.d): an OPN from or to a listed address may use the
       policies of its entry (migration of brown-field plants). */
    table legacy_src {
        key = {
            meta.k_src : exact;
        }
        actions = {
            set_legacy;
            NoAction;
        }
        size = LEGACY_SLOTS;
        default_action = NoAction;
    }

    table legacy_dst {
        key = {
            meta.k_dst : exact;
        }
        actions = {
            set_legacy;
            NoAction;
        }
        size = LEGACY_SLOTS;
        default_action = NoAction;
    }

    /* Anti-spoofing: the source addresses expected on each port (IPv4 as
       ::ffff:a.b.c.d/(96+prefix)). Permissive by default. */
    table src_guard {
        key = {
            standard_metadata.ingress_port : exact;
            meta.k_src                     : lpm;
        }
        actions = {
            guard_pass;
            guard_drop;
        }
        size = 1024;
        default_action = guard_pass;
    }

#ifdef SENDER_CHECK
    table sender_cert_table {
        key = {
            meta.cert_len : exact;
            meta.c256_0   : exact;
            meta.c256_1   : exact;
            meta.c256_2   : exact;
            meta.c256_3   : exact;
            meta.c256_4   : exact;
            meta.c256_5   : exact;
            meta.c256_6   : exact;
            meta.c128     : exact;
            meta.c64      : exact;
            meta.c32      : exact;
            meta.c16      : exact;
            meta.c8       : exact;
            meta.c4       : exact;
            meta.c2       : exact;
            meta.c1       : exact;
        }
        actions = {
            NoAction;
            drop;
        }
        size = 1024;
        default_action = drop;
    }
#endif

#ifdef SENDER_BLOCKS
    action set_sender(bit<32> id, bit<16> len) {
        meta.ts_id = id;
        meta.ts_len = len;
    }

    action set_block(bit<2048> data) {
        meta.blk_data = data;
    }

    /* serialNumber of a trusted leaf certificate -> its id and length.
       Written by the controller from the ledger; serials are unique among
       the trusted certificates (the controller enforces it). */
    table trusted_serial {
        key = {
            meta.serial_len : exact;
            meta.serial     : exact;
        }
        actions = {
            set_sender;
            drop;
        }
        size = CERT_SLOTS;
        default_action = drop;
    }

    /* (certificate id, block index) -> 256 bytes of its DER (the last block
       is shorter), right aligned. */
    table cert_block {
        key = {
            meta.blk_id  : exact;
            meta.blk_idx : exact;
        }
        actions = {
            set_block;
            drop;
        }
        size = CERT_SLOTS * CERT_BLOCKS;
        default_action = drop;
    }
#endif

    apply {
        pkiota_policy.apply();
        pkiota_flow_policy.apply();
        pkiota_flow_limits.apply();
        legacy_src.apply();
        legacy_dst.apply();
        dmac_forward.apply();

        bit<1>   act_drop = 0;
        bit<1>   act_resubmit = 0;
        bit<8>   ev = EV_NONE;
        bit<1>   eval_opn = 0;         /* run the checks on the OPN parsed at msg_off */
        bit<1>   stateless = 0;        /* ... of a flow without state */
        bit<1>   eval_field = 0;       /* a complete thumbprint ByteString is in field */
        bit<192> field = 0;
        bit<1>   deny = 0;
        bit<1>   allow = 0;         /* OPN allowed */
        bit<1>   pend = 0;

        bit<1>   have_slot = 0;
        bit<1>   new_slot = 0;
        bit<32>  slot = 0;
        bit<8>   st = ST_EMPTY;
        bit<8>   fl = 0;
        bit<32>  nx = 0;
        bit<32>  tseq = 0;
        bit<8>   kk = 0;
        bit<192> part = 0;
        bit<48>  ts = 0;
#ifdef SENDER_BLOCKS
        bit<32>  cid = 0;
        bit<32>  cseq = 0;
        bit<16>  ccl = 0;
        bit<32>  cnext = 0;
        bit<1>   cert_new = 0;      /* the OPN of this pass selected a trusted leaf */
        bit<1>   cert_hold = 0;     /* this pass is spent on the leaf comparison */
#endif

        bit<48>  now = standard_metadata.ingress_global_timestamp;
        bit<32>  seq = hdr.tcp.seqNo;
        bit<32>  seg_end = hdr.tcp.seqNo + meta.payload_len;

        if (meta.rs_count > MAX_RESUBMITS) {
            act_drop = 1;
            ev = EV_RESUBMIT_LIMIT;
        } else if (standard_metadata.parser_error != error.NoError) {
            act_drop = 1;
            ev = EV_MALFORMED;
        } else if (meta.l3_drop == 1) {
            act_drop = 1;
            ev = meta.l3_reason;
        } else if (meta.l4_bad == 1) {
            act_drop = 1;
            ev = EV_MALFORMED;
        } else if (hdr.tcp.isValid() && meta.rs_count == 0) {
            /* first pass only: bmv2 does not keep the ingress port of a
               resubmitted packet, which passed the guard on its first pass */
            src_guard.apply();
        }

        if (act_drop == 0 && hdr.tcp.isValid() && meta.guard_drop == 1) {
            act_drop = 1;
            ev = EV_SRC_GUARD;
        }

        if (act_drop == 0 && hdr.tcp.isValid()) {
            /* ---- sweep: the first pass of every TCP packet visits the next
               slot of the table; if it has expired (the conditions under
               which can_alloc may reuse it), it stops counting for its
               source. Without the sweep, the slots of directions that end
               without their own FIN/RST (a SYN never answered, a peer that
               aborts, an idle connection) would count until reused, and a
               source opening connections at a steady rate would reach its
               quota. A full round takes 2 x FLOW_SLOTS packets. ---- */
            if (meta.rs_count == 0) {
                bit<32> sp;
                sweep_ptr.read(sp, 0);
                if (sp >= FLOW_SLOTS_TOTAL) {
                    sp = 0;
                }
                sweep_ptr.write(0, sp + 1);
                bit<8>  sst;
                bit<8>  sfl;
                bit<48> sts;
                flow_state.read(sst, sp);
                flow_flags.read(sfl, sp);
                flow_ts.read(sts, sp);
                if ((sfl & FL_COUNTED) != 0 &&
                    (now - sts >= FLOW_IDLE_US ||
                     (sst == ST_TRACK && (sfl & FL_FIRST) != 0 && now - sts >= FLOW_EMBRYO_US) ||
                     ((sfl & FL_HALF) != 0 && sst != ST_DENIED && sst != ST_PENDING &&
                      now - sts >= FLOW_HALF_US))) {
                    bit<128> ssrc;
                    flow_src.read(ssrc, sp);
                    bit<32> sb;
                    hash(sb, HashAlgorithm.crc32, (bit<32>)0, { ssrc }, (bit<32>)SRC_BUCKETS);
                    bit<16> sc;
                    src_slots.read(sc, sb);
                    if (sc > 0) {
                        src_slots.write(sb, sc - 1);
                    }
                    flow_flags.write(sp, sfl & ~FL_COUNTED);
                }
            }

            /* ---- flow lookup (2-way, exact key) ---- */
            hash(meta.idx0, HashAlgorithm.crc32, (bit<32>)0,
                 { meta.k_src, meta.k_dst, meta.k_ports }, (bit<32>)FLOW_SLOTS);
            hash(meta.idx1, HashAlgorithm.crc16, (bit<32>)FLOW_SLOTS,
                 { meta.k_dst, meta.k_src, meta.k_ports }, (bit<32>)FLOW_SLOTS);
            hash(meta.sbucket, HashAlgorithm.crc32, (bit<32>)0,
                 { meta.k_src }, (bit<32>)SRC_BUCKETS);
            bit<16> scount;
            src_slots.read(scount, meta.sbucket);

            bit<128> s0; bit<128> d0; bit<32> p0;
            bit<128> s1; bit<128> d1; bit<32> p1;
            flow_src.read(s0, meta.idx0);
            flow_dst.read(d0, meta.idx0);
            flow_ports.read(p0, meta.idx0);
            flow_src.read(s1, meta.idx1);
            flow_dst.read(d1, meta.idx1);
            flow_ports.read(p1, meta.idx1);
            if (s0 == meta.k_src && d0 == meta.k_dst && p0 == meta.k_ports) {
                have_slot = 1;
                slot = meta.idx0;
            } else if (s1 == meta.k_src && d1 == meta.k_dst && p1 == meta.k_ports) {
                have_slot = 1;
                slot = meta.idx1;
            }
            if (have_slot == 1) {
                flow_state.read(st, slot);
                flow_flags.read(fl, slot);
                flow_next.read(nx, slot);
                flow_thumb_seq.read(tseq, slot);
                flow_thumb_have.read(kk, slot);
                flow_thumb_part.read(part, slot);
                flow_ts.read(ts, slot);
#ifdef SENDER_BLOCKS
                flow_cert_id.read(cid, slot);
                flow_cert_seq.read(cseq, slot);
                flow_cert_len.read(ccl, slot);
                flow_cert_next.read(cnext, slot);
#endif
            }

            /* a free or reusable slot, in case this packet starts tracking:
               empty, idle, closed, a SYN not followed by any payload in
               FLOW_EMBRYO_US (half-open directions, e.g. of a SYN flood), or
               a direction whose peer sent FIN and idle for FLOW_HALF_US */
            bit<1>  can_alloc = 0;
            bit<32> alloc_slot = 0;
            bit<1>  old_counted = 0;    /* the reused slot still counts for its source */
            bit<128> old_src = 0;
            bit<1>  counted = 0;        /* this packet's slot counts for its source */
            if (have_slot == 1 && (fl & FL_COUNTED) != 0) {
                counted = 1;
            }
            if (have_slot == 0) {
                bit<8> st0; bit<8> fl0; bit<48> ts0;
                bit<8> st1; bit<8> fl1; bit<48> ts1;
                flow_state.read(st0, meta.idx0);
                flow_flags.read(fl0, meta.idx0);
                flow_ts.read(ts0, meta.idx0);
                flow_state.read(st1, meta.idx1);
                flow_flags.read(fl1, meta.idx1);
                flow_ts.read(ts1, meta.idx1);
                if (st0 == ST_EMPTY || now - ts0 >= FLOW_IDLE_US ||
                    (st0 == ST_TRACK && (fl0 & FL_FIRST) != 0 && now - ts0 >= FLOW_EMBRYO_US) ||
                    ((fl0 & FL_HALF) != 0 && st0 != ST_DENIED && st0 != ST_PENDING &&
                     now - ts0 >= FLOW_HALF_US) ||
                    ((fl0 & FL_CLOSED) != 0 && st0 != ST_DENIED && st0 != ST_PENDING)) {
                    can_alloc = 1;
                    alloc_slot = meta.idx0;
                    old_src = s0;
                    if ((fl0 & FL_COUNTED) != 0) {
                        old_counted = 1;
                    }
                } else if (st1 == ST_EMPTY || now - ts1 >= FLOW_IDLE_US ||
                           (st1 == ST_TRACK && (fl1 & FL_FIRST) != 0 && now - ts1 >= FLOW_EMBRYO_US) ||
                           ((fl1 & FL_HALF) != 0 && st1 != ST_DENIED && st1 != ST_PENDING &&
                            now - ts1 >= FLOW_HALF_US) ||
                           ((fl1 & FL_CLOSED) != 0 && st1 != ST_DENIED && st1 != ST_PENDING)) {
                    can_alloc = 1;
                    alloc_slot = meta.idx1;
                    old_src = s1;
                    if ((fl1 & FL_COUNTED) != 0) {
                        old_counted = 1;
                    }
                }
            }
            /* a source at its quota cannot take a new slot, nor take back a
               slot that expired and no longer counts */
            bit<1> over_quota = 0;
            if (scount >= meta.src_quota) {
                over_quota = 1;
            }
            /* this packet would make its expired slot count again (FIN and
               RST do not: they release it) */
            bit<1> revive = 0;
            if (have_slot == 1 && counted == 0 && st != ST_EMPTY && (fl & FL_CLOSED) == 0 &&
                hdr.tcp.flags[0:0] == 0 && hdr.tcp.flags[2:2] == 0) {
                revive = 1;
            }
            bit<1> no_write = 0;        /* leave the slot as it is */

#ifdef SENDER_BLOCKS
            /* ---- leaf certificate bytes in this segment (sender_check_v2):
               each one is compared with the trusted certificate selected by
               the serial, the first time and in retransmissions alike. An
               OPN at the start of a segment of a verified direction is
               instead checked again from its header (below). ---- */
            if (hdr.tcp.flags[1:1] == 0 && meta.payload_len != 0 && have_slot == 1 &&
                (st == ST_PENDING || st == ST_VERIFIED) && ccl != 0 &&
                meta.rs_mode != RS_WIN && meta.rs_mode != RS_MSG &&
                !(st == ST_VERIFIED && meta.rs_mode == RS_NONE &&
                  meta.opc_kind == K_OPN && meta.msg_off == 0)) {
                bit<32> cend = cseq + (bit<32>)ccl;
                int<32> la = (int<32>)(cseq - seq);     /* leaf start and end, */
                int<32> lb = (int<32>)(cend - seq);     /* relative to this segment */
                bit<1>  overlap = 0;
                bit<32> lo = 0;
                bit<32> hi = meta.payload_len;
                if (lb > 0 && la < (int<32>)meta.payload_len) {
                    overlap = 1;
                    if (la > 0) {
                        lo = (bit<32>)la;
                    }
                    if (lb < (int<32>)meta.payload_len) {
                        hi = (bit<32>)lb;
                    }
                }
                bit<32> from = lo;
                if (meta.rs_mode == RS_CERT) {
                    /* the bytes read in this pass, inside one block */
                    bit<32> o = (bit<32>)meta.rs_skip;
                    bit<32> n = (bit<32>)meta.rs_clen;
                    bit<32> pos = seq + o - cseq;
                    bit<32> off = pos & 255;
                    bit<32> bl = (bit<32>)ccl - (pos & 0xFFFFFF00);
                    if (bl > 256) {
                        bl = 256;
                    }
                    /* bmv2 shifts by a constant of at most 256 bits, which
                       the compiler merges across statements, or by an 8-bit
                       variable: every shift below has a run-time amount of
                       at most 255 bits (z is 0, unknown to the compiler). */
                    bit<8> z = (bit<8>)(meta.rs_clen >> 9);
                    bit<2048> got = 0;
                    if (hdr.ck256.isValid()) { got = hdr.ck256.v; }
                    if (hdr.ck128.isValid()) { got = (bit<2048>)hdr.ck128.v; }
                    if (hdr.ck64.isValid()) {
                        got = got << (128 + z); got = got << (128 + z);
                        got = got << (128 + z); got = got << (128 + z);
                        got = got | (bit<2048>)hdr.ck64.v;
                    }
                    if (hdr.ck32.isValid()) {
                        got = got << (128 + z); got = got << (128 + z);
                        got = got | (bit<2048>)hdr.ck32.v;
                    }
                    if (hdr.ck16.isValid()) { got = (got << (128 + z)) | (bit<2048>)hdr.ck16.v; }
                    if (hdr.ck8.isValid())  { got = (got << (64 + z)) | (bit<2048>)hdr.ck8.v; }
                    if (hdr.ck4.isValid())  { got = (got << (32 + z)) | (bit<2048>)hdr.ck4.v; }
                    if (hdr.ck2.isValid())  { got = (got << (16 + z)) | (bit<2048>)hdr.ck2.v; }
                    if (hdr.ck1.isValid())  { got = (got << (8 + z)) | (bit<2048>)hdr.ck1.v; }
                    meta.chunk = got;
                    meta.blk_id = cid;
                    meta.blk_idx = (bit<8>)(pos >> 8);
                    switch (cert_block.apply().action_run) {
                        set_block: {
                            /* bytes off .. off+n-1 of the block, right aligned:
                               shift left by 256-bl+off bytes (drops the bytes
                               before off), then right by 256-n bytes, each as
                               eight shifts of that many bits. */
                            bit<2048> want = meta.blk_data;
                            bit<8> sl = (bit<8>)(256 - bl + off);
                            bit<8> sr = (bit<8>)(256 - n);
                            want = want << sl; want = want << sl; want = want << sl; want = want << sl;
                            want = want << sl; want = want << sl; want = want << sl; want = want << sl;
                            want = want >> sr; want = want >> sr; want = want >> sr; want = want >> sr;
                            want = want >> sr; want = want >> sr; want = want >> sr; want = want >> sr;
                            if (want != meta.chunk) {
                                deny = 1;
                                ev = EV_SENDER_MISMATCH;
                            }
                        }
                        default: {
                            /* removed by the controller (revocation) */
                            deny = 1;
                            ev = EV_SENDER_DENIED;
                        }
                    }
                    if (deny == 0) {
                        if ((int<32>)(seq + o - cnext) <= 0 && (int<32>)(seq + o + n - cnext) > 0) {
                            cnext = seq + o + n;
                        }
                        from = o + n;
                    }
                } else if (st == ST_PENDING && cnext != cend && (int<32>)(seq - cnext) > 0) {
                    /* leaf bytes missing before this segment: wait for them */
                    act_drop = 1;
                    ev = EV_OUT_OF_WINDOW;
                }
                if (deny == 1 || act_drop == 1) {
                    cert_hold = 1;
                } else if (overlap == 1 && from < hi) {
                    /* next bytes, up to the end of their block */
                    bit<32> n2 = 256 - ((seq + from - cseq) & 255);
                    if (n2 > hi - from) {
                        n2 = hi - from;
                    }
                    act_resubmit = 1;
                    meta.rs_mode = RS_CERT;
                    meta.rs_skip = (bit<16>)from;
                    meta.rs_clen = (bit<16>)n2;
                    cert_hold = 1;
                }
                /* otherwise every leaf byte of this segment matched: go on */
            }

#endif
            if (hdr.tcp.flags[1:1] == 1) {
                /* ---- SYN / SYN-ACK: start tracking this direction ---- */
                if (meta.payload_len != 0) {
                    act_drop = 1;
                    ev = EV_SYN_WITH_DATA;
                } else if (have_slot == 1) {
                    /* a denied or pending direction is not reset by a SYN */
                    if ((st == ST_DENIED || st == ST_PENDING) && now - ts < FLOW_IDLE_US) {
                        act_drop = 1;
                        ev = EV_FLOW_DENIED;
                    } else if (counted == 0 && over_quota == 1) {
                        /* the slot is closed or expired: taking it again counts */
                        act_drop = 1;
                        ev = EV_SRC_QUOTA;
                        no_write = 1;
                    } else {
                        new_slot = 1;
                    }
                } else if (over_quota == 1) {
                    act_drop = 1;
                    ev = EV_SRC_QUOTA;
                } else if (can_alloc == 1) {
                    slot = alloc_slot;
                    new_slot = 1;
                } else {
                    act_drop = 1;
                    ev = EV_FLOW_TABLE_FULL;
                }
                if (new_slot == 1) {
                    st = ST_TRACK;
                    fl = FL_FIRST;
                    nx = seq + 1;
                }
            } else if (revive == 1 && over_quota == 1) {
                /* an expired slot of a source at its quota */
                act_drop = 1;
                ev = EV_SRC_QUOTA;
                no_write = 1;
            } else if (meta.payload_len == 0) {
                /* ---- no payload: nothing to protect (FIN and RST: below) ---- */
            } else if (have_slot == 0 || st == ST_EMPTY) {
                /* ---- payload of a flow whose SYN was not seen ---- */
                if (meta.allow_untracked == 0) {
                    act_drop = 1;
                    ev = EV_UNTRACKED;
                } else if (meta.opc_kind == K_OPN && meta.msg_off == 0) {
                    /* start tracking here, so that the rest of this OPN (and of
                       the direction, if denied) is followed; without a free
                       slot the OPN must be decided in this segment */
                    eval_opn = 1;
                    if (have_slot == 1) {
                        new_slot = 1;
                    } else if (can_alloc == 1 && over_quota == 0) {
                        slot = alloc_slot;
                        new_slot = 1;
                    } else {
                        stateless = 1;
                    }
                    if (new_slot == 1) {
                        st = ST_TRACK;
                        fl = 0;
                        nx = seq;
                    }
                }
#ifdef SENDER_BLOCKS
            } else if (cert_hold == 1) {
                /* leaf comparison (above) */
#endif
            } else if (st == ST_DENIED) {
                act_drop = 1;
                ev = EV_FLOW_DENIED;
            } else if (st == ST_VERIFIED) {
                /* channel renewal: an OPN at the start of a segment is checked again */
                if (meta.opc_kind == K_OPN && meta.msg_off == 0) {
                    eval_opn = 1;
                }
            } else if (st == ST_TRACK) {
                bit<1> boundary = 0;
                int<32> d = (int<32>)(seq - nx);
                int<32> de = (int<32>)(seg_end - nx);
                if (meta.rs_mode == RS_MSG) {
                    boundary = 1;
                } else if (d == 0) {
                    boundary = 1;
                } else if (d > 0) {
                    /* bytes missing before this segment: wait for them */
                    act_drop = 1;
                    ev = EV_OUT_OF_WINDOW;
                } else if (meta.opc_kind == K_OPN && meta.msg_off == 0) {
                    /* retransmitted OPN: check it again */
                    eval_opn = 1;
                } else if (de > 0) {
                    /* a message starts inside this segment */
                    act_resubmit = 1;
                    meta.rs_mode = RS_MSG;
                    meta.rs_skip = (bit<16>)(nx - seq);
                }
                /* otherwise: retransmission of bytes already forwarded */
                if (boundary == 1) {
                    if (meta.opc_kind == K_NONE) {
                        if ((fl & FL_FIRST) != 0 && meta.msg_off == 0) {
                            st = ST_NONOPC;
                            ev = EV_NON_OPCUA;
                        } else {
                            st = ST_DENIED;
                            act_drop = 1;
                            ev = EV_UNEXPECTED_MSG;
                        }
                    } else if (meta.opc_kind == K_CTRL) {
                        /* before the OPN, a control message must be complete
                           and alone in the rest of the segment */
                        if (meta.msg_size >= 8 && meta.msg_size == meta.payload_len - meta.msg_off) {
                            nx = seq + meta.msg_off + meta.msg_size;
                            fl = fl & ~FL_FIRST;
                        } else {
                            act_drop = 1;
                            ev = EV_CTRL_INCOMPLETE;
                        }
                    } else if (meta.opc_kind == K_OPN) {
                        eval_opn = 1;
                    } else {
                        act_drop = 1;
                        ev = EV_UNEXPECTED_MSG;
                    }
                }
            } else if (st == ST_PENDING) {
                bit<32> need = tseq + (bit<32>)kk;
                int<32> dn = (int<32>)(seq - need);
                int<32> den = (int<32>)(seg_end - need);
                if (meta.rs_mode == RS_WIN) {
                    part = (part << (meta.thumb_have << 3)) | meta.thumb_bits;
                    kk = kk + meta.thumb_have;
                    if (kk == 24) {
                        eval_field = 1;
                        field = part;
                    }
                    /* otherwise the segment ends inside the thumbprint
                       ByteString: no body byte, forward it */
                } else if (den <= 0) {
                    /* header and certificate bytes before the thumbprint */
                } else if (dn > 0) {
                    act_drop = 1;
                    ev = EV_OUT_OF_WINDOW;
                } else {
                    bit<32> o = need - seq;
                    bit<32> l = 24 - (bit<32>)kk;
                    if (meta.payload_len - o < l) {
                        l = meta.payload_len - o;
                    }
                    act_resubmit = 1;
                    meta.rs_mode = RS_WIN;
                    meta.rs_skip = (bit<16>)o;
                    meta.rs_len = (bit<8>)l;
                }
            }
            /* ST_NONOPC: forward */

            /* ---- checks of an OPN ---- */
            if (eval_opn == 1) {
                if (meta.opn_bad == 1) {
                    deny = 1;
                    ev = EV_MALFORMED;
                } else if (meta.cert_null == 1) {
                    if (meta.allow_none == 1) {
                        allow = 1;
                        ev = EV_NONE_ALLOWED;
                    } else {
                        deny = 1;
                        ev = EV_NONE_DROP;
                    }
                } else if (meta.cert_too_large == 1) {
                    deny = 1;
                    ev = EV_CERT_TOO_LARGE;
#ifdef SENDER_CHECK
                } else if (meta.cert_incomplete == 1) {
                    deny = 1;
                    ev = EV_SENDER_INCOMPLETE;
#endif
                } else if (meta.thumb_have == 24) {
                    eval_field = 1;
                    field = meta.thumb_bits;
                } else {
                    pend = 1;
                }
            }

#ifdef SENDER_CHECK
            if (eval_opn == 1 && deny == 0 && allow == 0) {
                if (hdr.cert256[0].isValid()) { meta.c256_0 = hdr.cert256[0].v; }
                if (hdr.cert256[1].isValid()) { meta.c256_1 = hdr.cert256[1].v; }
                if (hdr.cert256[2].isValid()) { meta.c256_2 = hdr.cert256[2].v; }
                if (hdr.cert256[3].isValid()) { meta.c256_3 = hdr.cert256[3].v; }
                if (hdr.cert256[4].isValid()) { meta.c256_4 = hdr.cert256[4].v; }
                if (hdr.cert256[5].isValid()) { meta.c256_5 = hdr.cert256[5].v; }
                if (hdr.cert256[6].isValid()) { meta.c256_6 = hdr.cert256[6].v; }
                if (hdr.cert128.isValid()) { meta.c128 = hdr.cert128.v; }
                if (hdr.cert64.isValid())  { meta.c64  = hdr.cert64.v; }
                if (hdr.cert32.isValid())  { meta.c32  = hdr.cert32.v; }
                if (hdr.cert16.isValid())  { meta.c16  = hdr.cert16.v; }
                if (hdr.cert8.isValid())   { meta.c8   = hdr.cert8.v; }
                if (hdr.cert4.isValid())   { meta.c4   = hdr.cert4.v; }
                if (hdr.cert2.isValid())   { meta.c2   = hdr.cert2.v; }
                if (hdr.cert1.isValid())   { meta.c1   = hdr.cert1.v; }
                switch (sender_cert_table.apply().action_run) {
                    NoAction: { }
                    default: {
                        deny = 1;
                        eval_field = 0;
                        pend = 0;
                        ev = EV_SENDER_DENIED;
                    }
                }
            }
#endif

#ifdef SENDER_BLOCKS
            /* ---- sender certificate: its serial must select a trusted leaf
               of the same length; the bytes are compared afterwards ---- */
            if (eval_opn == 1 && deny == 0 && allow == 0) {
                if (meta.der_bad == 1) {
                    deny = 1;
                    ev = EV_MALFORMED;
                } else if (meta.der_incomplete == 1) {
                    deny = 1;
                    ev = EV_SENDER_INCOMPLETE;
                } else if (meta.leaf_len > meta.cert_len) {
                    deny = 1;
                    ev = EV_MALFORMED;
                } else if (meta.leaf_len > MAX_LEAF_BYTES) {
                    deny = 1;
                    ev = EV_CERT_TOO_LARGE;
                } else {
                    switch (trusted_serial.apply().action_run) {
                        set_sender: {
                            if (meta.ts_len == meta.leaf_len) {
                                cert_new = 1;
                            } else {
                                deny = 1;
                                ev = EV_SENDER_DENIED;
                            }
                        }
                        default: {
                            deny = 1;
                            ev = EV_SENDER_DENIED;
                        }
                    }
                }
                if (deny == 1) {
                    eval_field = 0;
                    pend = 0;
                }
            }
#endif

            /* ---- receiver thumbprint ---- */
            if (eval_field == 1 && deny == 0) {
                bit<32> tlen = field[167:160] ++ field[175:168] ++ field[183:176] ++ field[191:184];
                if (tlen == 20) {
                    meta.thumbprint = field[159:0];
                    switch (thumbprint_table.apply().action_run) {
                        NoAction: {
                            allow = 1;
                            ev = EV_OPN_ALLOWED;
                        }
                        default: {
                            deny = 1;
                            ev = EV_OPN_DENIED;
                        }
                    }
                } else if (tlen == 0xFFFFFFFF) {
                    /* Sign mode: no receiver thumbprint to check */
                    if (meta.allow_sign == 1) {
                        allow = 1;
                        ev = EV_SIGN_ALLOWED;
                    } else {
                        deny = 1;
                        ev = EV_SIGN_DROP;
                    }
                } else {
                    deny = 1;
                    ev = EV_THUMB_LEN_INVALID;
                }
            }

            if (pend == 1) {
                if (stateless == 1) {
                    /* cannot follow the stream without state: fail closed */
                    act_drop = 1;
                    ev = EV_PENDING_UNTRACKED;
                } else {
                    st = ST_PENDING;
                    tseq = seq + meta.thumb_off;
                    kk = meta.thumb_have;
                    part = meta.thumb_bits;
                    nx = seq + meta.msg_off + meta.msg_size;
                    ev = EV_OPN_PENDING;
#ifdef SENDER_BLOCKS
                    if (cert_new == 1) {
                        /* compare the leaf from its first byte, in this segment */
                        cid = meta.ts_id;
                        cseq = seq + meta.cert_off;
                        ccl = meta.leaf_len;
                        cnext = cseq;
                        bit<32> n1 = meta.payload_len - meta.cert_off;
                        if (n1 > 256) {
                            n1 = 256;
                        }
                        if (n1 > (bit<32>)ccl) {
                            n1 = (bit<32>)ccl;
                        }
                        act_resubmit = 1;
                        meta.rs_mode = RS_CERT;
                        meta.rs_skip = (bit<16>)meta.cert_off;
                        meta.rs_clen = (bit<16>)n1;
                    }
#endif
                }
            }
            if (deny == 1) {
                act_drop = 1;
                if (stateless == 0) {
                    st = ST_DENIED;
                }
            }
            if (allow == 1 && stateless == 0) {
                st = ST_VERIFIED;
            }

            /* ---- write back the flow state ---- */
            if (new_slot == 1 && old_counted == 1) {
                /* the reused slot no longer counts for the source of the
                   flow it held */
                bit<32> ob;
                bit<16> oc;
                hash(ob, HashAlgorithm.crc32, (bit<32>)0, { old_src }, (bit<32>)SRC_BUCKETS);
                src_slots.read(oc, ob);
                if (oc > 0) {
                    src_slots.write(ob, oc - 1);
                }
            }
            if (new_slot == 1) {
                have_slot = 1;
                flow_src.write(slot, meta.k_src);
                flow_dst.write(slot, meta.k_dst);
                flow_ports.write(slot, meta.k_ports);
                if (pend == 0) {
                    tseq = 0;
                    kk = 0;
                    part = 0;
                }
#ifdef SENDER_BLOCKS
                if (cert_new == 0) {
                    cid = 0;
                    cseq = 0;
                    ccl = 0;
                    cnext = 0;
                }
#endif
            }
            /* ---- end of a direction (FIN) or of the connection (RST), once
               the segment is forwarded (with or without payload) ---- */
            if ((hdr.tcp.flags[0:0] == 1 || hdr.tcp.flags[2:2] == 1) &&
                act_drop == 0 && act_resubmit == 0) {
                /* this direction is closed; a denied or pending one keeps
                   its state */
                if (have_slot == 1 && st != ST_DENIED && st != ST_PENDING) {
                    fl = fl | FL_CLOSED;
                }
                /* the other direction: a RST closes it, a FIN half-closes it
                   (reusable after FLOW_HALF_US idle) */
                bit<32> rports = meta.k_ports[15:0] ++ meta.k_ports[31:16];
                bit<32> ridx0;
                bit<32> ridx1;
                hash(ridx0, HashAlgorithm.crc32, (bit<32>)0,
                     { meta.k_dst, meta.k_src, rports }, (bit<32>)FLOW_SLOTS);
                hash(ridx1, HashAlgorithm.crc16, (bit<32>)FLOW_SLOTS,
                     { meta.k_src, meta.k_dst, rports }, (bit<32>)FLOW_SLOTS);
                bit<128> rs0; bit<128> rd0; bit<32> rp0;
                bit<128> rs1; bit<128> rd1; bit<32> rp1;
                flow_src.read(rs0, ridx0);
                flow_dst.read(rd0, ridx0);
                flow_ports.read(rp0, ridx0);
                flow_src.read(rs1, ridx1);
                flow_dst.read(rd1, ridx1);
                flow_ports.read(rp1, ridx1);
                bit<1>  rhave = 0;
                bit<32> rslot = 0;
                if (rs0 == meta.k_dst && rd0 == meta.k_src && rp0 == rports) {
                    rhave = 1;
                    rslot = ridx0;
                } else if (rs1 == meta.k_dst && rd1 == meta.k_src && rp1 == rports) {
                    rhave = 1;
                    rslot = ridx1;
                }
                if (rhave == 1 && (have_slot == 0 || rslot != slot)) {
                    bit<8> rstate;
                    bit<8> rfl;
                    flow_state.read(rstate, rslot);
                    flow_flags.read(rfl, rslot);
                    if (rstate != ST_EMPTY && rstate != ST_DENIED && rstate != ST_PENDING) {
                        if (hdr.tcp.flags[2:2] == 1) {
                            if ((rfl & FL_COUNTED) != 0) {
                                bit<32> rb;
                                hash(rb, HashAlgorithm.crc32, (bit<32>)0, { meta.k_dst },
                                     (bit<32>)SRC_BUCKETS);
                                bit<16> rc;
                                src_slots.read(rc, rb);
                                if (rc > 0) {
                                    src_slots.write(rb, rc - 1);
                                }
                            }
                            rfl = (rfl | FL_CLOSED) & ~FL_COUNTED;
                        } else {
                            rfl = rfl | FL_HALF;
                        }
                        flow_flags.write(rslot, rfl);
                    }
                }
            }

            if (have_slot == 1 && no_write == 0) {
                /* a live direction counts for its source, a closed one does
                   not: src_slots[b] is the number of slots with FL_COUNTED
                   whose source hashes to b */
                bit<1> live = 0;
                if (st != ST_EMPTY && (fl & FL_CLOSED) == 0) {
                    live = 1;
                }
                if (live == 1 && counted == 0) {
                    bit<16> nc;
                    src_slots.read(nc, meta.sbucket);
                    if (nc != 0xFFFF) {
                        src_slots.write(meta.sbucket, nc + 1);
                    }
                } else if (live == 0 && counted == 1) {
                    bit<16> dc;
                    src_slots.read(dc, meta.sbucket);
                    if (dc > 0) {
                        src_slots.write(meta.sbucket, dc - 1);
                    }
                }
                if (live == 1) {
                    fl = fl | FL_COUNTED;
                } else {
                    fl = fl & ~FL_COUNTED;
                }
                flow_state.write(slot, st);
                flow_flags.write(slot, fl);
                flow_next.write(slot, nx);
                flow_thumb_seq.write(slot, tseq);
                flow_thumb_have.write(slot, kk);
                flow_thumb_part.write(slot, part);
                flow_ts.write(slot, now);
#ifdef SENDER_BLOCKS
                flow_cert_id.write(slot, cid);
                flow_cert_seq.write(slot, cseq);
                flow_cert_len.write(slot, ccl);
                flow_cert_next.write(slot, cnext);
#endif
            }
        }

        if (act_drop == 1) {
            drop();
        } else if (act_resubmit == 1) {
            meta.rs_count = meta.rs_count + 1;
            ev = EV_RESUBMIT;
            resubmit_preserving_field_list(1);
        }
        if (ev != EV_NONE) {
            pkiota_events.count((bit<32>)ev);
        }
    }
}

/* ------------------------------------------------------------------ */
/* Egress, checksum, deparser                                          */
/* ------------------------------------------------------------------ */

control MyEgress(inout headers hdr,
                 inout metadata meta,
                 inout standard_metadata_t standard_metadata) {
    apply { }
}

control MyComputeChecksum(inout headers hdr, inout metadata meta) {
    apply { }
}

/* Packets are never modified: every extracted header is emitted back in
   parse order. */
control MyDeparser(packet_out packet, in headers hdr) {
    apply {
        packet.emit(hdr.ethernet);
        packet.emit(hdr.vlan);
        packet.emit(hdr.ipv4);
        packet.emit(hdr.ipv4_opts);
        packet.emit(hdr.ipv6);
        packet.emit(hdr.tcp);
        packet.emit(hdr.tcp_opts);
        packet.emit(hdr.gap);
        packet.emit(hdr.opcua);
        packet.emit(hdr.opn_sec1);
        packet.emit(hdr.opn_policy);
        packet.emit(hdr.opn_certlen);
#ifdef SENDER_BLOCKS
        packet.emit(hdr.leaf_seq);
        packet.emit(hdr.leaf_l1);
        packet.emit(hdr.leaf_l2);
        packet.emit(hdr.tbs_seq);
        packet.emit(hdr.tbs_l1);
        packet.emit(hdr.tbs_l2);
        packet.emit(hdr.der_ver);
        packet.emit(hdr.ser_hdr);
        packet.emit(hdr.sr16);
        packet.emit(hdr.sr8);
        packet.emit(hdr.sr4);
        packet.emit(hdr.sr2);
        packet.emit(hdr.sr1);
#endif
        packet.emit(hdr.cert_skip);
        packet.emit(hdr.cert256);
        packet.emit(hdr.cert128);
        packet.emit(hdr.cert64);
        packet.emit(hdr.cert32);
        packet.emit(hdr.cert16);
        packet.emit(hdr.cert8);
        packet.emit(hdr.cert4);
        packet.emit(hdr.cert2);
        packet.emit(hdr.cert1);
#ifdef SENDER_BLOCKS
        packet.emit(hdr.ck256);
        packet.emit(hdr.ck128);
        packet.emit(hdr.ck64);
        packet.emit(hdr.ck32);
        packet.emit(hdr.ck16);
        packet.emit(hdr.ck8);
        packet.emit(hdr.ck4);
        packet.emit(hdr.ck2);
        packet.emit(hdr.ck1);
#endif
        packet.emit(hdr.thumb);
        packet.emit(hdr.tb16);
        packet.emit(hdr.tb8);
        packet.emit(hdr.tb4);
        packet.emit(hdr.tb2);
        packet.emit(hdr.tb1);
    }
}

V1Switch(
    MyParser(),
    MyVerifyChecksum(),
    MyIngress(),
    MyEgress(),
    MyComputeChecksum(),
    MyDeparser()
) main;
