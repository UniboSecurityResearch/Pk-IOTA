#!/bin/bash
# Start simple_switch_grpc without a program: the controller installs it over
# P4Runtime (mutual TLS). Also used to restart the switch in the tests.
until [ -s /shared/pkiota/pki/ca.pem ] && [ -s /shared/pkiota/pki/s1.pem ]; do sleep 1; done
nohup simple_switch_grpc -i 1@eth0 -i 2@eth1 -i 3@eth2 --device-id 1 --no-p4 --thrift-port 9090 -- \
    --grpc-server-addr 100.0.1.1:50051 --grpc-server-ssl \
    --grpc-server-cacert /shared/pkiota/pki/ca.pem \
    --grpc-server-cert /shared/pkiota/pki/s1.pem --grpc-server-key /shared/pkiota/pki/s1-key.pem \
    --grpc-server-with-client-auth >> /shared/s1.log 2>&1 &
