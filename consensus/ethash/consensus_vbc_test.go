package ethash

import (
	"math/big"
	"testing"

	"github.com/virbicoin/go-virbicoin/core/types"
	"github.com/virbicoin/go-virbicoin/params"
)

func TestVBCCalcBlockReward(t *testing.T) {
	vbc := new(big.Int).SetUint64(1e18)
	tests := []struct {
		height uint64
		want   int64
	}{
		{0, 8},
		{2_100_000, 8},
		{4_199_999, 8},
		{4_200_000, 7},
		{6_299_999, 7},
		{6_300_000, 6},
		{8_400_000, 5},
		{10_500_000, 4},
		{12_600_000, 3},
		{14_700_000, 2},
		{16_800_000, 1},
		{20_000_000, 1},
	}

	for _, tc := range tests {
		got := calcBlockReward(new(big.Int).SetUint64(tc.height))
		want := new(big.Int).Mul(big.NewInt(tc.want), vbc)
		if got.Cmp(want) != 0 {
			t.Errorf("height %d: got reward %s, want %s", tc.height, got, want)
		}
	}

	if got := params.DifficultyBoundDivisor.Int64(); got != 512 {
		t.Fatalf("DifficultyBoundDivisor = %d, want 512", got)
	}
	if got := params.DurationLimit.Int64(); got != 12 {
		t.Fatalf("DurationLimit = %d, want 12", got)
	}
}

func TestVBCMicheRemovesTheBomb(t *testing.T) {
	parentDiff := big.NewInt(24_000_000_000)
	tests := []struct {
		number uint64
		gap    uint64
		uncles bool
		want   int64
	}{
		{5_199_999, 13, false, 24_000_000_000},
		{5_200_000, 13, false, 24_000_000_001},
		{6_299_999, 13, false, 24_000_001_024},
		{6_299_999, 5, true, 24_093_751_024},
		{6_300_000, 13, false, 24_000_000_000},
		{6_300_000, 5, true, 24_093_750_000},
		{7_500_000, 13, false, 24_000_000_000},
		{8_400_000, 40, false, 23_859_375_000},
	}

	calcU256Miche := MakeDifficultyCalculatorU256(nil)
	for _, tc := range tests {
		parent := &types.Header{
			Number:     new(big.Int).SetUint64(tc.number - 1),
			Time:       1_000_000,
			Difficulty: new(big.Int).Set(parentDiff),
		}
		if tc.uncles {
			parent.UncleHash = types.CalcUncleHash([]*types.Header{{}})
		} else {
			parent.UncleHash = types.EmptyUncleHash
		}
		got := CalcDifficulty(params.MainnetChainConfig, parent.Time+tc.gap, parent)
		want := big.NewInt(tc.want)
		if got.Cmp(want) != 0 {
			t.Errorf("block %d (gap=%d uncles=%v): got difficulty %s, want %s",
				tc.number, tc.gap, tc.uncles, got, want)
		}
		if tc.number >= 6_300_000 {
			if gotU256 := calcU256Miche(parent.Time+tc.gap, parent); gotU256.Cmp(want) != 0 {
				t.Errorf("u256 block %d (gap=%d uncles=%v): got difficulty %s, want %s",
					tc.number, tc.gap, tc.uncles, gotU256, want)
			}
		}
	}
}
