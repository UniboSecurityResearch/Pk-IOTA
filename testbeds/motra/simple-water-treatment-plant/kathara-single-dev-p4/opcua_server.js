// MOTRA OPC UA server for the Kathara/P4 testbed. Based on the node-opcua
// server of motra-images (opcua/server/nodejs-node-opcua/latest/src/server.js,
// source: https://github.com/node-opcua/node-opcua/issues/1391); installed as
// /usr/src/app/server.js by build_kathara_images.sh.
//
// The upstream server makes its own self-signed certificate, which neither the
// clients (they encrypt the OpenSecureChannel with /pki/server-cert.pem) nor
// the P4 tables know: every channel failed with "Invalid packet signature".
// This one uses the testbed PKI and trusts the testbed client certificate.
//   OPCUA_SERVER_CERT, OPCUA_SERVER_KEY  PEM certificate and key of the server
//   OPCUA_APPLICATION_URI                the URI SAN of OPCUA_SERVER_CERT
//   OPCUA_TRUSTED_CERTS                  comma separated PEM client certificates

import { OPCUAServer, OPCUACertificateManager, nodesets, SecurityPolicy } from "node-opcua";
import { fileURLToPath } from 'url';
import path from 'path';
import fs from 'fs';

function pemToDer(file) {
    const pem = fs.readFileSync(file, "utf8");
    return Buffer.from(pem.replace(/-----(BEGIN|END) CERTIFICATE-----/g, "").replace(/\s+/g, ""), "base64");
}

async function main() {

    // Fixes for ES Module
    const __filename = fileURLToPath(import.meta.url);
    const __dirname = path.dirname(__filename);

    const xmlFiles = [
        nodesets.standard,
        path.join(__dirname, "./nodesets", "Server.NodeSet2.xml"),
    ];

    const serverCertificateManager = new OPCUACertificateManager({
        rootFolder: path.resolve("/certs/opcua/"),
        automaticallyAcceptUnknownCertificate: false,
    });
    await serverCertificateManager.initialize();
    for (const file of (process.env.OPCUA_TRUSTED_CERTS || "").split(",").filter(Boolean)) {
        await serverCertificateManager.trustCertificate(pemToDer(file));
        console.log("Trusted client certificate", file);
    }

    const options = {
        port: 4840,
        sessionTimeout:  30000, // get a shorter timeout for testbed measurements
        maxConnectionsPerEndpoint: 50,
        resourcePath: "/KRITIS3M/", // Configured Endpoint
        serverCertificateManager,
        buildInfo: {
            productName: "Pentesting Server",
            buildNumber: "1.0.0",
            buildDate: new Date(),
        },
        serverCapabilities: {
            maxSessions: 100,
        },
        skipOwnNamespace: true,
        nodeset_filename: xmlFiles,
        securityPolicies: [ SecurityPolicy.None, SecurityPolicy.Basic256Sha256 ],
    };
    if (process.env.OPCUA_SERVER_CERT && process.env.OPCUA_SERVER_KEY) {
        options.certificateFile = process.env.OPCUA_SERVER_CERT;
        options.privateKeyFile = process.env.OPCUA_SERVER_KEY;
        options.serverInfo = { applicationUri: process.env.OPCUA_APPLICATION_URI || "urn:motra:opcua-server" };
    }
    const server = new OPCUAServer(options);

    await server.initialize();
    await server.start();
    console.log("Started OPC UA Node Server! ");
    console.log("Server is now listening on: ", server.getEndpointUrl());
}

main().catch((error) => {
    console.error("Error: ", error);
    process.exit(1);
});
