package main

import (
	"fmt"
	"testing"

	"github.com/metacubex/mihomo/config"
)

// TestMeowXwanSubscription catches a stale Clash.Meta checkout even if the
// Flutter UI recognizes xwan. Parse the profile without opening a connection.
func TestMeowXwanSubscription(t *testing.T) {
	profile := "proxies:\n"
	for _, mode := range []string{"plain", "quic", "stun", "dtls", "ascii", "aes", "salamander"} {
		profile += fmt.Sprintf("  - {name: test-%s, type: xwan, server: 127.0.0.1, port: 443, password: test", mode)
		if mode != "plain" {
			profile += fmt.Sprintf(", obfs: %s, obfs-password: test", mode)
		}
		profile += "}\n"
	}
	cfg, err := config.Parse([]byte(profile))
	if err != nil {
		t.Fatal(err)
	}
	for _, mode := range []string{"plain", "quic", "stun", "dtls", "ascii", "aes", "salamander"} {
		p := cfg.Proxies["test-"+mode]
		if p == nil || p.Type().String() != "Xwan" || !p.SupportUDP() {
			t.Fatalf("%s: expected Xwan with UDP", mode)
		}
	}
}
