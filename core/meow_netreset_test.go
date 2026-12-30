package main

import (
	"testing"

	"github.com/metacubex/mihomo/component/netreset"
)

func TestHandoverResetsPoolsSeparatelyFromManualClose(t *testing.T) {
	resets := 0
	defer netreset.Register(func() { resets++ })()
	handleCloseConnections(false)
	if resets != 0 {
		t.Fatal("manual close reset the network")
	}
	handleCloseConnections(true)
	if resets != 1 {
		t.Fatalf("got %d network resets, want 1", resets)
	}
}
