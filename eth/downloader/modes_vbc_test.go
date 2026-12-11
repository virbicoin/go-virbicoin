package downloader

import "testing"

// Gvbc 1.9.x synced in "fast" mode by default and wrote "fast" into dumped config files. There is
// no fast sync any more: "fast" is read as "full" and remembered, so the node can warn about it.
func TestVBCFastSyncModeReadAsFull(t *testing.T) {
	mode := SnapSync
	if err := mode.UnmarshalText([]byte("fast")); err != nil {
		t.Fatalf("fast: %v", err)
	}
	if mode != FullSync {
		t.Fatalf("fast read as %v, want full", mode)
	}
	if !FastReadAsFull() {
		t.Fatal("reading fast was not recorded")
	}
	if b, err := mode.MarshalText(); err != nil || string(b) != "full" {
		t.Fatalf("written back as %q (%v), want full", b, err)
	}
	if err := mode.UnmarshalText([]byte("turbo")); err == nil {
		t.Fatal("an unknown sync mode was accepted")
	}
}
