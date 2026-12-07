module github.com/UniboSecurityResearch/Pk-IOTA/controller

go 1.24.0

require (
	github.com/antoninbas/p4runtime-go-client v0.0.0-00010101000000-000000000000
	github.com/p4lang/p4runtime v1.4.0-rc.5
	golang.org/x/crypto v0.42.0
	google.golang.org/grpc v1.75.1
	google.golang.org/protobuf v1.36.9
	gopkg.in/yaml.v3 v3.0.0-20220512140231-539c8e751b99
)

require (
	github.com/davecgh/go-spew v1.1.1 // indirect
	github.com/golang/protobuf v1.5.4 // indirect
	github.com/pmezard/go-difflib v1.0.0 // indirect
	github.com/stretchr/testify v1.7.0 // indirect
	golang.org/x/net v0.43.0 // indirect
	golang.org/x/sys v0.36.0 // indirect
	golang.org/x/text v0.29.0 // indirect
	google.golang.org/genproto/googleapis/rpc v0.0.0-20250707201910-8d1bb00bc6a7 // indirect
)

// The UniboSecurityResearch fork of the P4Runtime Go client, pinned at the
// commit P4ICS uses.
replace github.com/antoninbas/p4runtime-go-client => github.com/UniboSecurityResearch/p4runtime-go-client v0.0.0-20240229113452-54dc0995943f
