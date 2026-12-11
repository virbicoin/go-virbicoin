package utils

import (
	"testing"

	"github.com/urfave/cli/v2"
	"github.com/virbicoin/go-virbicoin/eth/downloader"
	"github.com/virbicoin/go-virbicoin/eth/ethconfig"
	"github.com/virbicoin/go-virbicoin/internal/flags"
	"github.com/virbicoin/go-virbicoin/node"
)

// Gvbc 1.9.x took transactions signed without a chain id (pre-EIP-155) over RPC and had no
// switch for it, so the switch is on unless it is turned off.
func TestVBCAllowUnprotectedTxsDefault(t *testing.T) {
	for _, tt := range []struct {
		args []string
		want bool
	}{
		{nil, true},
		{[]string{"--rpc.allow-unprotected-txs"}, true},
		{[]string{"--rpc.allow-unprotected-txs=false"}, false},
	} {
		cfg := node.DefaultConfig
		app := cli.NewApp()
		app.Flags = []cli.Flag{AllowUnprotectedTxs}
		app.Action = func(ctx *cli.Context) error {
			setHTTP(ctx, &cfg)
			return nil
		}
		if err := app.Run(append([]string{"gvbc"}, tt.args...)); err != nil {
			t.Fatalf("%v: %v", tt.args, err)
		}
		if cfg.AllowUnprotectedTxs != tt.want {
			t.Errorf("%v: AllowUnprotectedTxs = %v, want %v", tt.args, cfg.AllowUnprotectedTxs, tt.want)
		}
	}
}

// Gvbc 1.9.x synced in "fast" mode by default. That mode is gone: "fast" is read as "full", and
// the default is full, which syncs from Ovbc peers too (snap needs peers that serve snap).
func TestVBCSyncMode(t *testing.T) {
	if ethconfig.Defaults.SyncMode != downloader.FullSync {
		t.Fatalf("default sync mode %v, want full", ethconfig.Defaults.SyncMode)
	}
	defer func(m downloader.SyncMode) { defaultSyncMode = m }(defaultSyncMode)
	for _, tt := range []struct {
		arg  string
		want downloader.SyncMode
	}{
		{"fast", downloader.FullSync},
		{"full", downloader.FullSync},
		{"snap", downloader.SnapSync},
	} {
		var got downloader.SyncMode
		app := cli.NewApp()
		app.Flags = []cli.Flag{SyncModeFlag}
		app.Action = func(ctx *cli.Context) error {
			got = *flags.GlobalTextMarshaler(ctx, SyncModeFlag.Name).(*downloader.SyncMode)
			return nil
		}
		if err := app.Run([]string{"gvbc", "--syncmode", tt.arg}); err != nil {
			t.Fatalf("--syncmode %s: %v", tt.arg, err)
		}
		if got != tt.want {
			t.Errorf("--syncmode %s: got %v, want %v", tt.arg, got, tt.want)
		}
	}
	if !downloader.FastReadAsFull() {
		t.Error("reading fast was not recorded")
	}
}
