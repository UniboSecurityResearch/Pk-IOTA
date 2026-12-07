import asyncio
import sys
from pathlib import Path
import socket

import logging
sys.path.insert(0, "..")
from asyncua import Server
from asyncua import ua
from asyncua.crypto.permission_rules import SimpleRoleRuleset
from asyncua.server.user_managers import CertificateUserManager
from asyncua.crypto.cert_gen import setup_self_signed_certificate
from asyncua.crypto.validator import CertificateValidator, CertificateValidatorOptions
from cryptography.x509.oid import ExtendedKeyUsageOID
from asyncua.crypto.truststore import TrustStore


logging.basicConfig(level=logging.DEBUG)


USE_TRUST_STORE = True

async def main():
    cert_base = Path(__file__).parent
    server_cert = Path(cert_base / "server-certificate.der")
    server_private_key = Path(cert_base / "server-private-key.pem")

    host_name = socket.gethostname()
    server_app_uri = f"urn:{host_name}:Ulisse:UA_server"


    cert_user_manager = CertificateUserManager()
    client_cert_path = Path("/certificates/trusted/certs/client-certificate.der")
    if client_cert_path.is_file():
        await cert_user_manager.add_user(str(client_cert_path), name="test_user")
    else:
        # Users are loaded once, here: starting the server before the client
        # certificate is installed guarantees BadUserAccessDenied for every session.
        print(f"WARNING: no client certificate at {client_cert_path}; "
              "all authenticated sessions will be rejected", flush=True)

    server = Server(user_manager=cert_user_manager)

    await server.init()

    await server.set_application_uri(server_app_uri)
    server.set_endpoint("opc.tcp://0.0.0.0:4840/freeopcua/server/")
    server.set_security_policy([ua.SecurityPolicyType.Basic256Sha256_SignAndEncrypt],
                               permission_ruleset=SimpleRoleRuleset())

    # Below is only required if the server should generate its own certificate,
    # It will renew also when the valid datetime range is out of range (on startup, no on runtime)
    await setup_self_signed_certificate(server_private_key,
                                        server_cert,
                                        server_app_uri,
                                        host_name,
                                        [ExtendedKeyUsageOID.CLIENT_AUTH, ExtendedKeyUsageOID.SERVER_AUTH],
                                        {
                                            'countryName': 'IT',
                                            'stateOrProvinceName': 'IT',
                                            'localityName': 'Bologna',
                                            'organizationName': "UniBo",
                                        })

    # load server certificate and private key. This enables endpoints
    # with signing and encryption.
    await server.load_certificate(str(server_cert))
    await server.load_private_key(str(server_private_key))

    if USE_TRUST_STORE:
        trust_store = TrustStore([Path('/certificates/trusted/certs')], [])
        await trust_store.load()
        validator = CertificateValidator(options=CertificateValidatorOptions.BASIC_VALIDATION | CertificateValidatorOptions.PEER_CLIENT,
                                         trust_store = trust_store)
    else:
        validator = CertificateValidator(options=CertificateValidatorOptions.BASIC_VALIDATION | CertificateValidatorOptions.PEER_CLIENT)
    server.set_certificate_validator(validator)

    # set up our own namespace, not really necessary but should as spec
    uri = "http://example.org/server"
    idx = await server.register_namespace(uri)

    # populating our address space
    myobj = await server.nodes.objects.add_object(idx, "MyObject")
    myvar = await myobj.add_variable(idx, "MyVariable", 0.0)
    await myvar.set_writable()  # Set MyVariable to be writable by clients
    # Written and read back by the campaign clients; the server never changes it.
    setpoint = await myobj.add_variable(idx, "MySetpoint", 0.0)
    await setpoint.set_writable()

    # starting!

    async with server:
        while True:
            await asyncio.sleep(1)
            current_val = await myvar.get_value()
            count = current_val + 0.1
            await myvar.write_value(count)


if __name__ == "__main__":
    logging.basicConfig(level=logging.DEBUG)
    asyncio.run(main())
