/* Pk-IOTA interoperability tool on open62541 (C): an OPC UA server or
 * client with Sign&Encrypt that accepts any peer certificate, as the
 * endpoints of the formal model (every protection comes from the network).
 *
 *   pkiota_ua_c server <cert.der> <key.der> <port> <applicationUri>
 *   pkiota_ua_c client <url> <cert.der> <key.der> <applicationUri> <policyUri>
 *
 * The client prints one JSON line (ok, error, policy, t_start, t_session,
 * t_end) and exits 0 if the session was created and a node was read. */
#include <open62541/client_config_default.h>
#include <open62541/client_highlevel.h>
#include <open62541/plugin/certificategroup_default.h>
#include <open62541/server.h>
#include <open62541/server_config_default.h>

#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>

static UA_ByteString load(const char *path) {
    UA_ByteString b = UA_BYTESTRING_NULL;
    FILE *f = fopen(path, "rb");
    if(!f) return b;
    fseek(f, 0, SEEK_END);
    long n = ftell(f);
    fseek(f, 0, SEEK_SET);
    if(n > 0 && UA_ByteString_allocBuffer(&b, (size_t)n) == UA_STATUSCODE_GOOD &&
       fread(b.data, 1, (size_t)n, f) != (size_t)n)
        UA_ByteString_clear(&b);
    fclose(f);
    return b;
}

static double now(void) {
    struct timeval tv;
    gettimeofday(&tv, NULL);
    return (double)tv.tv_sec + (double)tv.tv_usec / 1e6;
}

static volatile UA_Boolean running = true;
static void stop(int sig) { (void)sig; running = false; }

static int run_server(char **argv) {
    UA_ByteString cert = load(argv[2]), key = load(argv[3]);
    UA_String uri = UA_STRING(argv[5]);
    UA_Server *server = UA_Server_new();
    UA_ServerConfig *c = UA_Server_getConfig(server);
    UA_StatusCode rv = UA_ServerConfig_setDefaultWithSecurityPolicies(
        c, (UA_UInt16)atoi(argv[4]), &cert, &key, NULL, 0, NULL, 0, NULL, 0);
    if(rv != UA_STATUSCODE_GOOD) {
        fprintf(stderr, "server configuration: %s\n", UA_StatusCode_name(rv));
        return 1;
    }
    UA_CertificateGroup_AcceptAll(&c->secureChannelPKI);
    UA_CertificateGroup_AcceptAll(&c->sessionPKI);
    /* the applicationUri of the certificate, in the description and in
     * every endpoint */
    UA_String_clear(&c->applicationDescription.applicationUri);
    UA_String_copy(&uri, &c->applicationDescription.applicationUri);
    for(size_t i = 0; i < c->endpointsSize; i++) {
        UA_String_clear(&c->endpoints[i].server.applicationUri);
        UA_String_copy(&uri, &c->endpoints[i].server.applicationUri);
    }
    signal(SIGINT, stop);
    signal(SIGTERM, stop);
    printf("SERVER_READY\n");
    fflush(stdout);
    rv = UA_Server_run(server, &running);
    UA_Server_delete(server);
    UA_ByteString_clear(&cert);
    UA_ByteString_clear(&key);
    return rv == UA_STATUSCODE_GOOD ? 0 : 1;
}

static int run_client(char **argv) {
    UA_ByteString cert = load(argv[3]), key = load(argv[4]);
    UA_String uri = UA_STRING(argv[5]);
    UA_Client *client = UA_Client_new();
    UA_ClientConfig *cc = UA_Client_getConfig(client);
    UA_StatusCode rv = UA_ClientConfig_setDefaultEncryption(cc, cert, key, NULL, 0, NULL, 0);
    if(rv == UA_STATUSCODE_GOOD) {
        UA_CertificateGroup_AcceptAll(&cc->certificateVerification);
        cc->securityMode = UA_MESSAGESECURITYMODE_SIGNANDENCRYPT;
        UA_String_clear(&cc->securityPolicyUri);
        cc->securityPolicyUri = UA_STRING_ALLOC(argv[6]);
        UA_String_clear(&cc->clientDescription.applicationUri);
        UA_String_copy(&uri, &cc->clientDescription.applicationUri);
        cc->timeout = 10000;
    }
    double t_start = now(), t_session = 0;
    if(rv == UA_STATUSCODE_GOOD)
        rv = UA_Client_connect(client, argv[2]);
    if(rv == UA_STATUSCODE_GOOD) {
        t_session = now();
        UA_QualifiedName qn;
        UA_QualifiedName_init(&qn);
        rv = UA_Client_readBrowseNameAttribute(client, UA_NODEID_NUMERIC(0, UA_NS0ID_SERVER), &qn);
        UA_QualifiedName_clear(&qn);
    }
    double t_end = now();
    printf("{\"ok\": %s, \"error\": \"%s\", \"stack\": \"open62541\", \"policy\": \"%s\", "
           "\"t_start\": %.6f, \"t_session\": %.6f, \"t_end\": %.6f}\n",
           rv == UA_STATUSCODE_GOOD ? "true" : "false", UA_StatusCode_name(rv), argv[6],
           t_start, t_session, t_end);
    fflush(stdout);
    UA_Client_disconnect(client);
    UA_Client_delete(client);
    UA_ByteString_clear(&cert);
    UA_ByteString_clear(&key);
    return rv == UA_STATUSCODE_GOOD ? 0 : 1;
}

int main(int argc, char **argv) {
    if(argc == 6 && !strcmp(argv[1], "server"))
        return run_server(argv);
    if(argc == 7 && !strcmp(argv[1], "client"))
        return run_client(argv);
    fprintf(stderr, "usage: %s server <cert.der> <key.der> <port> <applicationUri>\n"
                    "       %s client <url> <cert.der> <key.der> <applicationUri> <policyUri>\n",
            argv[0], argv[0]);
    return 2;
}
