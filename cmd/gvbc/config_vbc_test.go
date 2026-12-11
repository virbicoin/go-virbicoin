package main

import (
	"os"
	"path/filepath"
	"testing"

	"github.com/virbicoin/go-virbicoin/eth/downloader"
)

// Config files dumped by Gvbc 1.9.x say SyncMode = "fast", its default. They still load, as full.
func TestVBCLoadConfigFastSyncMode(t *testing.T) {
	file := filepath.Join(t.TempDir(), "config.toml")
	if err := os.WriteFile(file, []byte("[Eth]\nNetworkId = 329\nSyncMode = \"fast\"\n"), 0600); err != nil {
		t.Fatal(err)
	}
	var cfg gethConfig
	if err := loadConfig(file, &cfg); err != nil {
		t.Fatalf("loadConfig: %v", err)
	}
	if cfg.Eth.SyncMode != downloader.FullSync {
		t.Fatalf("SyncMode %v, want full", cfg.Eth.SyncMode)
	}
}
