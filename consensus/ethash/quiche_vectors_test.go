package ethash

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"math/big"
	"os"
	"testing"

	"github.com/virbicoin/go-virbicoin/common"
	"github.com/virbicoin/go-virbicoin/core/rawdb"
	"github.com/virbicoin/go-virbicoin/core/state"
	"github.com/virbicoin/go-virbicoin/core/types"
	"github.com/virbicoin/go-virbicoin/params"
)

// The reward vectors around the Quiche fork (block 4,200,000: 8 -> 7 VBC). The same file is tested
// by open-virbicoin, vbc-pool and vbc-explorer; its amounts come from the written rule, not from a
// client. The pinned hash keeps this copy the same as theirs.
const quicheVectorsSHA256 = "05025d487101ad54472b6938bf8ee37e89593e6bbb242d692e30344370c8ba39"

type quicheVectors struct {
	ChainID         uint64 `json:"chainId"`
	ForkBlock       uint64 `json:"forkBlock"`
	RewardBeforeWei string `json:"rewardBeforeWei"`
	RewardAfterWei  string `json:"rewardAfterWei"`
	Cases           []struct {
		Name      string   `json:"name"`
		Block     uint64   `json:"block"`
		Uncles    []uint64 `json:"uncles"`
		MinerWei  string   `json:"minerWei"`
		UncleWei  []string `json:"uncleWei"`
		IssuedWei string   `json:"issuedWei"`
	} `json:"cases"`
}

func loadQuicheVectors(t *testing.T) quicheVectors {
	t.Helper()
	raw, err := os.ReadFile("testdata/quiche_reward_vectors.json")
	if err != nil {
		t.Fatal(err)
	}
	if sum := sha256.Sum256(raw); hex.EncodeToString(sum[:]) != quicheVectorsSHA256 {
		t.Fatalf("testdata/quiche_reward_vectors.json is not the shared file: sha256 %x", sum)
	}
	var vectors quicheVectors
	if err := json.Unmarshal(raw, &vectors); err != nil {
		t.Fatal(err)
	}
	if len(vectors.Cases) == 0 {
		t.Fatal("no cases in the vector file")
	}
	return vectors
}

// The block the reward code switches at, the block the fork ID counts and the two rewards are the
// ones of the shared vectors.
func TestQuicheForkBlockMatchesTheVectors(t *testing.T) {
	vectors := loadQuicheVectors(t)
	if got := params.MainnetChainConfig.ChainID.Uint64(); got != vectors.ChainID {
		t.Fatalf("the mainnet chain ID is %d, the vectors are for chain %d", got, vectors.ChainID)
	}
	if got := FirstReductionBlock.Uint64(); got != vectors.ForkBlock {
		t.Errorf("FirstReductionBlock is %d, the vectors say %d", got, vectors.ForkBlock)
	}
	if got := params.MainnetChainConfig.QuicheBlock; got == nil || got.Uint64() != vectors.ForkBlock {
		t.Errorf("MainnetChainConfig.QuicheBlock is %v, the vectors say %d", got, vectors.ForkBlock)
	}
	if got := calcBlockReward(new(big.Int).SetUint64(vectors.ForkBlock - 1)).String(); got != vectors.RewardBeforeWei {
		t.Errorf("reward of the last block before the fork: got %s, want %s", got, vectors.RewardBeforeWei)
	}
	if got := calcBlockReward(new(big.Int).SetUint64(vectors.ForkBlock)).String(); got != vectors.RewardAfterWei {
		t.Errorf("reward of the fork block: got %s, want %s", got, vectors.RewardAfterWei)
	}
}

// Every case goes through accumulateRewards, the code that credits the miner of a block and the
// miners of the uncles it includes, on an empty state: the balances afterwards are the rewards.
func TestQuicheRewardVectors(t *testing.T) {
	vectors := loadQuicheVectors(t)
	miner := common.HexToAddress("0x00000000000000000000000000000000000000a0")
	for _, c := range vectors.Cases {
		if len(c.Uncles) != len(c.UncleWei) {
			t.Fatalf("%s: %d uncles but %d amounts", c.Name, len(c.Uncles), len(c.UncleWei))
		}
		statedb, err := state.New(common.Hash{}, state.NewDatabase(rawdb.NewMemoryDatabase()), nil)
		if err != nil {
			t.Fatal(err)
		}
		header := &types.Header{Number: new(big.Int).SetUint64(c.Block), Coinbase: miner}
		var uncles []*types.Header
		for i, height := range c.Uncles {
			uncles = append(uncles, &types.Header{
				Number:   new(big.Int).SetUint64(height),
				Coinbase: common.BytesToAddress([]byte{0xb0, byte(i)}),
			})
		}
		accumulateRewards(params.MainnetChainConfig, statedb, header, uncles)

		issued := new(big.Int).Set(statedb.GetBalance(miner))
		if got := statedb.GetBalance(miner).String(); got != c.MinerWei {
			t.Errorf("%s: the miner of block %d gets %s, want %s", c.Name, c.Block, got, c.MinerWei)
		}
		for i, uncle := range uncles {
			issued.Add(issued, statedb.GetBalance(uncle.Coinbase))
			if got := statedb.GetBalance(uncle.Coinbase).String(); got != c.UncleWei[i] {
				t.Errorf("%s: the miner of uncle %d in block %d gets %s, want %s", c.Name, uncle.Number, c.Block, got, c.UncleWei[i])
			}
		}
		if issued.String() != c.IssuedWei {
			t.Errorf("%s: block %d issues %s, want %s", c.Name, c.Block, issued, c.IssuedWei)
		}
	}
}
