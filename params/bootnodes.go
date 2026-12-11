// Copyright 2015 The go-ethereum Authors
// This file is part of the go-ethereum library.
//
// The go-ethereum library is free software: you can redistribute it and/or modify
// it under the terms of the GNU Lesser General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// The go-ethereum library is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Lesser General Public License for more details.
//
// You should have received a copy of the GNU Lesser General Public License
// along with the go-ethereum library. If not, see <http://www.gnu.org/licenses/>.

package params

import "github.com/virbicoin/go-virbicoin/common"

// MainnetBootnodes are the enode URLs of the P2P bootstrap nodes running on
// the VirBiCoin main network.
var MainnetBootnodes = []string{
	// VirBiCoin Official Go Bootnodes
	"enode://e8853097e51e155d6bac72b9ebff92ccdf5aa8ee9a845b92f6af969120b9ed017d6b79f231cf05f68e68237a824946f502b84914e0737e81c7a252a0174764f8@158.101.131.198:28329", // bootnode-oci-ap-tokyo-1-ad-1-fd-1-01
	"enode://141e23b0dc593a3e3474485d470df0057f2d710cd2d5dec733a7f2f8e6df81b034c4f5ff65e192af604c0d0f8bf2c53d2671190e3c9dcf78ada91e8810a43e54@158.101.135.30:28329",  // bootnode-oci-ap-tokyo-1-ad-1-fd-2-01
	"enode://5cbeac4421f1a882c73bbdfab43aa58980a780b317ec99837f28ba089bf2a2f775cc3a3769ababbffd48be6d81b172d91ae4b7303c3b2ee4f9611783d68524e7@203.76.244.131:28329",  // bootnode-starry-osaka-01
}

// TestnetBootnodes are the enode URLs of the P2P bootstrap nodes running on the
// VirBiCoin Testnet (chain ID 3290). Pass a testnet node with --bootnodes if empty.
var TestnetBootnodes = []string{}

// Legacy Ethereum testnet bootnode slices left empty for upstream symbol compatibility.
var RopstenBootnodes = []string{}
var SepoliaBootnodes = []string{}
var RinkebyBootnodes = []string{}
var GoerliBootnodes = []string{}
var KilnBootnodes = []string{}
var V5Bootnodes = []string{}

// KnownDNSNetwork returns an empty string so VirBiCoin never queries Ethereum DNS discovery lists.
func KnownDNSNetwork(genesis common.Hash, protocol string) string {
	return ""
}
