package forkid

import (
	"testing"

	"github.com/virbicoin/go-virbicoin/common"
	"github.com/virbicoin/go-virbicoin/params"
)

func TestVBCForkIDCreation(t *testing.T) {
	type testcase struct {
		head uint64
		want ID
	}
	tests := []struct {
		name    string
		config  *params.ChainConfig
		genesis common.Hash
		cases   []testcase
	}{
		{
			name:    "mainnet",
			config:  params.MainnetChainConfig,
			genesis: params.MainnetGenesisHash,
			cases: []testcase{
				{0, ID{Hash: checksumToBytes(0xf5da9347), Next: 4200000}},
				{4199999, ID{Hash: checksumToBytes(0xf5da9347), Next: 4200000}},
				{4200000, ID{Hash: checksumToBytes(0xb1f5e1df), Next: 6300000}},
				{6300000, ID{Hash: checksumToBytes(0xfeca00ef), Next: 8400000}},
				{8400000, ID{Hash: checksumToBytes(0x4d19c844), Next: 10500000}},
				{10500000, ID{Hash: checksumToBytes(0x2c145385), Next: 12600000}},
				{12600000, ID{Hash: checksumToBytes(0x38365c02), Next: 14700000}},
				{14700000, ID{Hash: checksumToBytes(0xcc3f4fb0), Next: 16800000}},
				{16800000, ID{Hash: checksumToBytes(0x0b9b3d84), Next: 0}},
				{100000000, ID{Hash: checksumToBytes(0x0b9b3d84), Next: 0}},
				{500000000, ID{Hash: checksumToBytes(0x0b9b3d84), Next: 0}},
			},
		},
		{
			name:    "testnet-3290",
			config:  params.VirbicoinTestnetChainConfig,
			genesis: params.TestnetGenesisHash,
			cases: []testcase{
				{0, ID{Hash: checksumToBytes(0xca0bfaa5), Next: 1000}},
				{999, ID{Hash: checksumToBytes(0xca0bfaa5), Next: 1000}},
				{1000, ID{Hash: checksumToBytes(0x0b1f6a26), Next: 0}},
				{4200000, ID{Hash: checksumToBytes(0x0b1f6a26), Next: 0}},
				{100000000, ID{Hash: checksumToBytes(0x0b1f6a26), Next: 0}},
			},
		},
	}

	for _, tt := range tests {
		if err := tt.config.CheckConfigForkOrder(); err != nil {
			t.Fatalf("%s: CheckConfigForkOrder() unexpected error: %v", tt.name, err)
		}
		for _, tc := range tt.cases {
			if have := NewID(tt.config, tt.genesis, tc.head); have != tc.want {
				t.Errorf("%s head=%d: fork ID mismatch: have %x, want %x", tt.name, tc.head, have, tc.want)
			}
		}
	}
}
