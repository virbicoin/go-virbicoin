package core

import (
	"testing"

	"github.com/virbicoin/go-virbicoin/params"
)

func TestVBCGenesisHashes(t *testing.T) {
	mainnet := DefaultGenesisBlock()
	if got := mainnet.ToBlock().Hash(); got != params.MainnetGenesisHash {
		t.Fatalf("mainnet genesis hash = %s, want %s", got.Hex(), params.MainnetGenesisHash.Hex())
	}
	if mainnet.Config.ChainID.Uint64() != 329 {
		t.Fatalf("mainnet chainID = %d, want 329", mainnet.Config.ChainID.Uint64())
	}

	testnet := DefaultTestnetGenesisBlock()
	if got := testnet.ToBlock().Hash(); got != params.TestnetGenesisHash {
		t.Fatalf("testnet genesis hash = %s, want %s", got.Hex(), params.TestnetGenesisHash.Hex())
	}
	if testnet.Config.ChainID.Uint64() != 3290 {
		t.Fatalf("testnet chainID = %d, want 3290", testnet.Config.ChainID.Uint64())
	}
}
