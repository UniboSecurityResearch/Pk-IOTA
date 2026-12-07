#!/usr/bin/env python3
"""OPC UA endpoints of the Pk-IOTA end-to-end lab (asyncua).

  pkiota_ua.py gencert --name NAME --out DIR [--bits 2048]
  pkiota_ua.py server  --cert C.der --key K.pem [--port 4840]
  pkiota_ua.py client  --url opc.tcp://H:P/ --cert C.der --key K.pem
                       [--timeout 10] [--hold 0] [--lifetime-ms 0]

Endpoints accept any peer certificate (no trust list), as in the formal
model: trust is enforced only by the Pk-IOTA switch. Servers expose only
Basic256Sha256 SignAndEncrypt (GetEndpoints still runs on a None channel).

The client prints one JSON line: {"ok": bool, "phase": ..., "error": ...,
"t_start": ..., "t_end": ..., "reads": n} and exits 0 only on success. With
--hold it keeps reading for that many seconds (channel renewals included,
--lifetime-ms makes them frequent) and reports when the session broke.
"""
import argparse
import asyncio
import datetime
import hashlib
import json
import logging
import socket
import sys
import time
from pathlib import Path

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.x509.oid import ExtendedKeyUsageOID, NameOID

from asyncua import Client, Server, ua
from asyncua.crypto.security_policies import (SecurityPolicyAes128Sha256RsaOaep,
                                              SecurityPolicyAes256Sha256RsaPss,
                                              SecurityPolicyBasic256Sha256)

NAMESPACE = "http://pkiota.example/e2e"
SUBJECT = [
    (NameOID.COUNTRY_NAME, "IT"),
    (NameOID.LOCALITY_NAME, "Bologna"),
    (NameOID.ORGANIZATION_NAME, "UniBo Pk-IOTA e2e"),
]


def gencert(args):
    """Self-signed application instance certificate (RSA, SHA-256), with the
    application URI in the subjectAltName as OPC UA requires."""
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    cert_file, key_file = out / f"{args.name}.der", out / f"{args.name}-key.pem"
    host = socket.gethostname()
    uri = f"urn:{host}:pkiota:{args.name}"
    key = rsa.generate_private_key(public_exponent=65537, key_size=args.bits)
    name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, args.name)] +
                     [x509.NameAttribute(oid, v) for oid, v in SUBJECT])
    now = datetime.datetime.now(datetime.timezone.utc)
    cert = (x509.CertificateBuilder()
            .subject_name(name).issuer_name(name).public_key(key.public_key())
            .serial_number(x509.random_serial_number())
            .not_valid_before(now - datetime.timedelta(minutes=5))
            .not_valid_after(now + datetime.timedelta(days=args.days))
            .add_extension(x509.SubjectAlternativeName([x509.UniformResourceIdentifier(uri),
                                                        x509.DNSName(host)]), critical=False)
            .add_extension(x509.BasicConstraints(ca=False, path_length=None), critical=True)
            .add_extension(x509.KeyUsage(digital_signature=True, content_commitment=True,
                                         key_encipherment=True, data_encipherment=True,
                                         key_agreement=False, key_cert_sign=False, crl_sign=False,
                                         encipher_only=False, decipher_only=False), critical=True)
            .add_extension(x509.ExtendedKeyUsage([ExtendedKeyUsageOID.CLIENT_AUTH,
                                                  ExtendedKeyUsageOID.SERVER_AUTH]), critical=False)
            .sign(key, hashes.SHA256()))
    key_file.write_bytes(key.private_bytes(serialization.Encoding.PEM,
                                           serialization.PrivateFormat.TraditionalOpenSSL,
                                           serialization.NoEncryption()))
    der = cert.public_bytes(serialization.Encoding.DER)
    cert_file.write_bytes(der)
    print(json.dumps({"cert": str(cert_file), "key": str(key_file), "size": len(der), "uri": uri,
                      "thumbprint": hashlib.sha1(der).hexdigest()}))


def app_uri(cert_file):
    cert = x509.load_der_x509_certificate(Path(cert_file).read_bytes())
    san = cert.extensions.get_extension_for_class(x509.SubjectAlternativeName).value
    return san.get_values_for_type(x509.UniformResourceIdentifier)[0]


# Sign&Encrypt policies offered by the server and selectable by the client
POLICIES = {
    "basic256sha256": (SecurityPolicyBasic256Sha256, ua.SecurityPolicyType.Basic256Sha256_SignAndEncrypt),
    "aes128_sha256_rsaoaep": (SecurityPolicyAes128Sha256RsaOaep,
                              ua.SecurityPolicyType.Aes128Sha256RsaOaep_SignAndEncrypt),
    "aes256_sha256_rsapss": (SecurityPolicyAes256Sha256RsaPss,
                             ua.SecurityPolicyType.Aes256Sha256RsaPss_SignAndEncrypt),
}


async def server(args):
    srv = Server()
    await srv.init()
    await srv.set_application_uri(app_uri(args.cert))
    srv.set_endpoint(f"opc.tcp://0.0.0.0:{args.port}/")
    srv.set_security_policy([t for _, t in POLICIES.values()])
    await srv.load_certificate(args.cert)
    await srv.load_private_key(args.key)
    idx = await srv.register_namespace(NAMESPACE)
    obj = await srv.nodes.objects.add_object(idx, "Plant")
    var = await obj.add_variable(idx, "Counter", 0)
    await var.set_writable()
    async with srv:
        print(f"SERVER_READY port={args.port}", flush=True)
        n = 0
        while True:
            await asyncio.sleep(0.5)
            n += 1
            await var.write_value(n)


async def client(args):
    res = {"ok": False, "phase": "connect", "error": "", "url": args.url, "reads": 0,
           "t_start": time.time(), "t_end": None}
    c = Client(url=args.url, timeout=args.timeout)
    c.application_uri = app_uri(args.cert)
    if args.lifetime_ms:
        c.secure_channel_timeout = args.lifetime_ms
    try:
        if args.server_uri:
            # asyncua derives the ServerUri of CreateSession from the URL;
            # UA-.NET servers require their ApplicationUri there
            create_session = c.uaclient.create_session

            async def with_server_uri(params):
                params.ServerUri = args.server_uri
                return await create_session(params)
            c.uaclient.create_session = with_server_uri
        if args.policy == "sign-encrypt":
            await c.set_security(POLICIES[args.security_policy][0], certificate=args.cert,
                                 private_key=args.key, mode=ua.MessageSecurityMode.SignAndEncrypt)
        res["phase"] = "session"
        await asyncio.wait_for(c.connect(), timeout=args.timeout)
        try:
            if args.read == "server":   # any server (interoperability): the Server object
                read = c.get_node(ua.ObjectIds.Server).read_browse_name
            else:
                idx = await c.get_namespace_index(NAMESPACE)
                read = (await c.nodes.objects.get_child([f"{idx}:Plant", f"{idx}:Counter"])).read_value
            res["phase"] = "read"
            await read()
            res["reads"] = 1
            res["t_session"] = time.time()
            deadline = time.time() + args.hold
            while time.time() < deadline:
                await asyncio.sleep(args.interval)
                await asyncio.wait_for(read(), timeout=args.timeout)
                res["reads"] += 1
            res["ok"] = True
        finally:
            try:
                await asyncio.wait_for(c.disconnect(), timeout=3)
            except Exception:
                pass
    except BaseException as e:  # asyncio.TimeoutError, ConnectionError, ua errors
        res["error"] = f"{type(e).__name__}: {e}"
    res["t_end"] = time.time()
    print(json.dumps(res), flush=True)
    return 0 if res["ok"] else 1


async def mitm(args):
    """Middleperson: a rogue server (certificate args.cert) for the victim
    client and, behind it, a rogue client with the same certificate towards
    the real server. It mirrors the real Counter into its own; the attack
    works only if both secure channels are established. The upstream result
    is written to args.result as JSON."""
    up = {"ok": False, "error": "", "url": args.up_url, "t_start": time.time()}
    c = Client(url=args.up_url, timeout=args.timeout)
    c.application_uri = app_uri(args.cert)
    upstream = None
    try:
        await c.set_security(SecurityPolicyBasic256Sha256, certificate=args.cert, private_key=args.key,
                             mode=ua.MessageSecurityMode.SignAndEncrypt)
        await asyncio.wait_for(c.connect(), timeout=args.timeout)
        idx = await c.get_namespace_index(NAMESPACE)
        upstream = await c.nodes.objects.get_child([f"{idx}:Plant", f"{idx}:Counter"])
        up["value"] = await upstream.read_value()
        up["ok"] = True
    except BaseException as e:
        up["error"] = f"{type(e).__name__}: {e}"
    up["t_end"] = time.time()
    Path(args.result).write_text(json.dumps(up) + "\n")
    srv = Server()
    await srv.init()
    await srv.set_application_uri(app_uri(args.cert))
    srv.set_endpoint(f"opc.tcp://0.0.0.0:{args.port}/")
    srv.set_security_policy([ua.SecurityPolicyType.Basic256Sha256_SignAndEncrypt])
    await srv.load_certificate(args.cert)
    await srv.load_private_key(args.key)
    idx = await srv.register_namespace(NAMESPACE)
    obj = await srv.nodes.objects.add_object(idx, "Plant")
    var = await obj.add_variable(idx, "Counter", 0)
    async with srv:
        print(f"MITM_READY port={args.port} upstream_ok={up['ok']}", flush=True)
        while True:
            await asyncio.sleep(0.5)
            if upstream is not None:
                try:
                    await var.write_value(await upstream.read_value())
                except Exception:
                    upstream = None


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    g = sub.add_parser("gencert")
    g.add_argument("--name", required=True)
    g.add_argument("--out", required=True)
    g.add_argument("--bits", type=int, default=2048)
    g.add_argument("--days", type=int, default=365)
    s = sub.add_parser("server")
    s.add_argument("--cert", required=True)
    s.add_argument("--key", required=True)
    s.add_argument("--port", type=int, default=4840)
    c = sub.add_parser("client")
    c.add_argument("--url", required=True)
    c.add_argument("--cert", required=True)
    c.add_argument("--key", required=True)
    c.add_argument("--timeout", type=float, default=10)
    c.add_argument("--hold", type=float, default=0)
    c.add_argument("--interval", type=float, default=0.5)
    c.add_argument("--lifetime-ms", type=int, default=0)
    c.add_argument("--policy", choices=["sign-encrypt", "none"], default="sign-encrypt")
    c.add_argument("--security-policy", choices=sorted(POLICIES), default="basic256sha256")
    c.add_argument("--server-uri", default="", help="ServerUri of CreateSession (the server ApplicationUri)")
    c.add_argument("--read", choices=["plant", "server"], default="plant",
                   help="node to read: the Counter of pkiota_ua.py servers, or the Server object of any server")
    m = sub.add_parser("mitm")
    m.add_argument("--up-url", required=True)
    m.add_argument("--cert", required=True)
    m.add_argument("--key", required=True)
    m.add_argument("--port", type=int, default=4842)
    m.add_argument("--timeout", type=float, default=10)
    m.add_argument("--result", required=True)
    args = p.parse_args()
    logging.basicConfig(level=logging.WARNING)
    if args.cmd == "gencert":
        gencert(args)
    elif args.cmd == "server":
        asyncio.run(server(args))
    elif args.cmd == "mitm":
        asyncio.run(mitm(args))
    else:
        sys.exit(asyncio.run(client(args)))


if __name__ == "__main__":
    main()
