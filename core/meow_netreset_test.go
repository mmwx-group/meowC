package main

import (
	"testing"

	"github.com/metacubex/mihomo/component/netreset"
	"github.com/metacubex/mihomo/tunnel/statistic"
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

type handoverTracker struct {
	statistic.Tracker
	closes int
}

func (*handoverTracker) ID() string                   { return "handover-test" }
func (c *handoverTracker) Close() error               { c.closes++; return nil }
func (*handoverTracker) Info() *statistic.TrackerInfo { return &statistic.TrackerInfo{} }
func TestHandoverKeepsActiveConnections(t *testing.T) {
	c := new(handoverTracker)
	statistic.DefaultManager.Join(c)
	defer statistic.DefaultManager.Leave(c)
	handleCloseConnections(true)
	if c.closes != 0 {
		t.Fatal("handover interrupted a live stream")
	}
	handleCloseConnections(false)
	if c.closes != 1 {
		t.Fatal("explicit close-all no longer closes the stream")
	}
}
