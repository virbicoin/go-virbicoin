#!/usr/bin/env bash
#
# cross-client-testnet-check.sh — Run gvbc and ovbc side by side on the built-in
# VirBiCoin Testnet (chain ID 3290) and check that the two clients agree.
#
# The script starts two throwaway nodes that listen on 127.0.0.1 only:
#   - gvbc --testnet, mining with one CPU thread, and
#   - ovbc --chain virbicoin-testnet, as a plain full node,
# connects them with admin_addPeer and checks that:
#   1. both report chain ID 0xcda and network ID 3290,
#   2. both start from the public testnet's genesis block
#      0x653f32f8764deca7f0a4263f7cba4b6d5cb321a846e3af38b02b58610082c83c,
#   3. they accept each other as peers (same EIP-2124 fork ID), and
#   4. ovbc imports the blocks gvbc mines, with the same hash for every block
#      from #0 to #MIN_BLOCKS.
# Discovery, bootnodes and NAT port mapping are off, so neither node talks to
# anything but the other one. Data directories live in a temporary directory
# that is removed on exit, together with both processes.
#
# Usage (from the go-virbicoin checkout, after `make gvbc` and a release build
# of open-virbicoin next to it):
#   scripts/cross-client-testnet-check.sh
#
# Environment:
#   GVBC_BIN      gvbc binary (default: <go-virbicoin>/build/bin/gvbc)
#   OVBC_BIN      ovbc binary
#                 (default: <go-virbicoin>/../open-virbicoin/target/release/ovbc)
#   MIN_BLOCKS    blocks to mine and compare after the genesis block (default: 2)
#   PORT_BASE     first of five consecutive local TCP ports (default: 39290)
#   ETHASH_DIR    directory for gvbc's Ethash DAG (default: inside the temporary
#                 directory). gvbc generates the epoch-0 DAG (about 1 GiB, and
#                 the next epoch's in the background) before it mines its first
#                 block; point this at a lasting directory such as ~/.ethash to
#                 reuse it between runs.
#   MINE_TIMEOUT  seconds to wait for gvbc to mine MIN_BLOCKS blocks, DAG
#                 generation included (default: 900)
#   SYNC_TIMEOUT  seconds to wait for ovbc to import them (default: 180)
#   KEEP_TMP      set to 1 to keep the temporary directory and the node logs
#
# Requirements: bash and curl.
#
set -euo pipefail

readonly GENESIS_HASH=0x653f32f8764deca7f0a4263f7cba4b6d5cb321a846e3af38b02b58610082c83c
readonly CHAIN_ID_HEX=0xcda
readonly NETWORK_ID=3290
# The testnet faucet address, funded in the genesis block; it only receives the
# rewards of this throwaway local chain.
readonly ETHERBASE=0x20832b8b6ad8c20b344b877b12d2d02dec846f56

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
GVBC_BIN=${GVBC_BIN:-$REPO_ROOT/build/bin/gvbc}
OVBC_BIN=${OVBC_BIN:-$REPO_ROOT/../open-virbicoin/target/release/ovbc}
MIN_BLOCKS=${MIN_BLOCKS:-2}
PORT_BASE=${PORT_BASE:-39290}
MINE_TIMEOUT=${MINE_TIMEOUT:-900}
SYNC_TIMEOUT=${SYNC_TIMEOUT:-180}
KEEP_TMP=${KEEP_TMP:-0}

log() { printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*"; }
fail() {
	printf '[%s] FAIL: %s\n' "$(date +%H:%M:%S)" "$*" >&2
	exit 1
}

for var in MIN_BLOCKS PORT_BASE MINE_TIMEOUT SYNC_TIMEOUT; do
	case ${!var} in
	'' | *[!0-9]*) fail "$var must be a whole number (got '${!var}')" ;;
	esac
done
[ "$MIN_BLOCKS" -ge 1 ] || fail "MIN_BLOCKS must be at least 1"
[ "$PORT_BASE" -ge 1024 ] && [ "$PORT_BASE" -le 65530 ] || fail "PORT_BASE must be between 1024 and 65530"

readonly GVBC_P2P_PORT=$PORT_BASE
readonly GVBC_HTTP_PORT=$((PORT_BASE + 1))
readonly OVBC_P2P_PORT=$((PORT_BASE + 2))
readonly OVBC_HTTP_PORT=$((PORT_BASE + 3))
readonly OVBC_WS_PORT=$((PORT_BASE + 4))

command -v curl >/dev/null 2>&1 || fail "curl is required"
[ -x "$GVBC_BIN" ] || fail "gvbc not found at $GVBC_BIN (run 'make gvbc' or set GVBC_BIN)"
[ -x "$OVBC_BIN" ] || fail "ovbc not found at $OVBC_BIN (build open-virbicoin with 'cargo build --release' or set OVBC_BIN)"

port_in_use() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }
for port in "$GVBC_P2P_PORT" "$GVBC_HTTP_PORT" "$OVBC_P2P_PORT" "$OVBC_HTTP_PORT" "$OVBC_WS_PORT"; do
	if port_in_use "$port"; then
		fail "127.0.0.1:$port is already in use; set PORT_BASE to a free range of five ports"
	fi
done

TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/vbc-testnet-check.XXXXXX")
ETHASH_DIR=${ETHASH_DIR:-$TMP_DIR/ethash}
PIDS=()
NAMES=()

cleanup() {
	local status=$? i pid waited
	trap - EXIT INT TERM
	if [ "$status" -ne 0 ]; then
		for name in gvbc ovbc; do
			if [ -s "$TMP_DIR/$name.log" ]; then
				printf -- '--- last lines of the %s log ---\n' "$name" >&2
				tail -n 25 "$TMP_DIR/$name.log" >&2 || true
			fi
		done
	fi
	for i in ${PIDS[@]+"${!PIDS[@]}"}; do
		kill -TERM "${PIDS[$i]}" 2>/dev/null || true
	done
	for i in ${PIDS[@]+"${!PIDS[@]}"}; do
		pid=${PIDS[$i]}
		waited=0
		while kill -0 "$pid" 2>/dev/null && [ "$waited" -lt 30 ]; do
			sleep 1
			waited=$((waited + 1))
		done
		if kill -0 "$pid" 2>/dev/null; then
			log "${NAMES[$i]} did not stop within 30 s; killing it"
			kill -KILL "$pid" 2>/dev/null || true
		fi
		wait "$pid" 2>/dev/null || true
	done
	if [ "$KEEP_TMP" = 1 ]; then
		log "kept $TMP_DIR (node logs: gvbc.log, ovbc.log)"
	else
		rm -rf -- "$TMP_DIR"
	fi
	exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

check_alive() {
	local i
	for i in ${PIDS[@]+"${!PIDS[@]}"}; do
		kill -0 "${PIDS[$i]}" 2>/dev/null || fail "${NAMES[$i]} exited unexpectedly"
	done
}

# rpc PORT METHOD [PARAMS] prints the raw JSON-RPC response (or nothing).
rpc() {
	curl -sS --max-time 10 -H 'Content-Type: application/json' \
		--data "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"$2\",\"params\":${3:-[]}}" \
		"http://127.0.0.1:$1/" 2>/dev/null || true
}

# rpc_result PORT METHOD [PARAMS] prints a string result (or nothing).
rpc_result() {
	rpc "$@" | sed -n 's/.*"result":"\([^"]*\)".*/\1/p' || true
}

# block_number PORT prints the node's head block number (-1 if unknown).
block_number() {
	local hex
	hex=$(rpc_result "$1" eth_blockNumber)
	case $hex in
	0x[0-9a-fA-F]*) printf '%d\n' "$hex" ;;
	*) echo -1 ;;
	esac
}

# peer_count PORT prints the node's peer count (0 if unknown).
peer_count() {
	local hex
	hex=$(rpc_result "$1" net_peerCount)
	case $hex in
	0x[0-9a-fA-F]*) printf '%d\n' "$hex" ;;
	*) echo 0 ;;
	esac
}

# block_hash PORT NUMBER prints the hash of a canonical block (or nothing).
block_hash() {
	rpc "$1" eth_getBlockByNumber "[\"$(printf '0x%x' "$2")\",false]" |
		grep -o '"hash":"0x[0-9a-f]\{64\}"' | head -n 1 | cut -d'"' -f4 || true
}

# node_id ENODE prints the 128-hex-digit node ID of an enode URL (or nothing).
node_id() {
	local id=${1#enode://}
	id=${id%%@*}
	case $id in
	*[!0-9a-f]*) ;;
	*) [ "${#id}" -eq 128 ] && echo "$id" ;;
	esac
	return 0
}

# wait_rpc NAME PORT waits until the node answers eth_chainId.
wait_rpc() {
	local deadline=$((SECONDS + 60))
	until [ -n "$(rpc_result "$2" eth_chainId)" ]; do
		check_alive
		[ "$SECONDS" -lt "$deadline" ] || fail "$1 did not answer on 127.0.0.1:$2 within 60 s"
		sleep 1
	done
}

log "temporary directory: $TMP_DIR"
log "starting gvbc --testnet (P2P $GVBC_P2P_PORT, HTTP $GVBC_HTTP_PORT, mining to the faucet address)"
"$GVBC_BIN" --testnet \
	--datadir "$TMP_DIR/gvbc" \
	--port "$GVBC_P2P_PORT" --nat none --nodiscover --netrestrict 127.0.0.0/8 --maxpeers 5 \
	--ipcdisable \
	--http --http.addr 127.0.0.1 --http.port "$GVBC_HTTP_PORT" --http.api eth,net,web3,admin \
	--mine --miner.threads 1 --miner.etherbase "$ETHERBASE" \
	--ethash.dagdir "$ETHASH_DIR" \
	--cache 256 \
	>"$TMP_DIR/gvbc.log" 2>&1 &
PIDS+=("$!")
NAMES+=(gvbc)

log "starting ovbc --chain virbicoin-testnet (P2P $OVBC_P2P_PORT, HTTP $OVBC_HTTP_PORT, WS $OVBC_WS_PORT)"
"$OVBC_BIN" --chain virbicoin-testnet \
	--base-path "$TMP_DIR/ovbc" \
	--port "$OVBC_P2P_PORT" --interface local --nat none --no-discovery \
	--no-warp --no-ipc \
	--jsonrpc-interface local --jsonrpc-port "$OVBC_HTTP_PORT" \
	--jsonrpc-apis web3,eth,net,parity,parity_set \
	--ws-interface local --ws-port "$OVBC_WS_PORT" \
	--no-color \
	>"$TMP_DIR/ovbc.log" 2>&1 &
PIDS+=("$!")
NAMES+=(ovbc)

wait_rpc gvbc "$GVBC_HTTP_PORT"
wait_rpc ovbc "$OVBC_HTTP_PORT"
log "gvbc: $(rpc_result "$GVBC_HTTP_PORT" web3_clientVersion)"
log "ovbc: $(rpc_result "$OVBC_HTTP_PORT" web3_clientVersion)"

# 1-2. Chain ID, network ID and genesis block.
for node in gvbc ovbc; do
	if [ "$node" = gvbc ]; then port=$GVBC_HTTP_PORT; else port=$OVBC_HTTP_PORT; fi
	chain_id=$(rpc_result "$port" eth_chainId)
	[ "$chain_id" = "$CHAIN_ID_HEX" ] || fail "$node: eth_chainId is '${chain_id}', want $CHAIN_ID_HEX"
	network_id=$(rpc_result "$port" net_version)
	[ "$network_id" = "$NETWORK_ID" ] || fail "$node: net_version is '${network_id}', want $NETWORK_ID"
	genesis=$(block_hash "$port" 0)
	[ "$genesis" = "$GENESIS_HASH" ] || fail "$node: genesis hash is '${genesis}', want $GENESIS_HASH"
	log "$node: chain ID $chain_id, network ID $network_id, genesis $genesis"
done

# 3. Peer the nodes: gvbc dials ovbc; if that has not worked after 20 s, ovbc
# dials gvbc as well. A fork ID mismatch makes both handshakes fail.
ovbc_id=$(node_id "$(rpc_result "$OVBC_HTTP_PORT" parity_enode)")
[ -n "$ovbc_id" ] || fail "could not read ovbc's node ID (parity_enode)"
rpc "$GVBC_HTTP_PORT" admin_addPeer "[\"enode://$ovbc_id@127.0.0.1:$OVBC_P2P_PORT\"]" |
	grep -q '"result":true' || fail "gvbc refused admin_addPeer"
log "gvbc: admin_addPeer enode://${ovbc_id:0:16}...@127.0.0.1:$OVBC_P2P_PORT"
deadline=$((SECONDS + 60))
fallback_at=$((SECONDS + 20))
until [ "$(peer_count "$GVBC_HTTP_PORT")" -ge 1 ] && [ "$(peer_count "$OVBC_HTTP_PORT")" -ge 1 ]; do
	check_alive
	[ "$SECONDS" -lt "$deadline" ] || fail "the nodes did not peer within 60 s (fork ID or protocol mismatch?)"
	if [ -n "$fallback_at" ] && [ "$SECONDS" -ge "$fallback_at" ]; then
		gvbc_id=$(node_id "$(rpc "$GVBC_HTTP_PORT" admin_nodeInfo | grep -o '"enode":"[^"]*"' | head -n 1 | cut -d'"' -f4 || true)")
		if [ -n "$gvbc_id" ]; then
			rpc "$OVBC_HTTP_PORT" parity_addReservedPeer "[\"enode://$gvbc_id@127.0.0.1:$GVBC_P2P_PORT\"]" >/dev/null
			log "ovbc: parity_addReservedPeer enode://${gvbc_id:0:16}...@127.0.0.1:$GVBC_P2P_PORT"
		fi
		fallback_at=
	fi
	sleep 1
done
log "peered: gvbc has $(peer_count "$GVBC_HTTP_PORT") peer(s), ovbc has $(peer_count "$OVBC_HTTP_PORT")"

# 4a. Mining. The first block waits for the Ethash DAG.
log "waiting for gvbc to mine $MIN_BLOCKS block(s); it generates the Ethash DAG first (DAG directory: $ETHASH_DIR)"
deadline=$((SECONDS + MINE_TIMEOUT))
next_note=$((SECONDS + 15))
until [ "$(block_number "$GVBC_HTTP_PORT")" -ge "$MIN_BLOCKS" ]; do
	check_alive
	[ "$SECONDS" -lt "$deadline" ] || fail "gvbc did not mine $MIN_BLOCKS block(s) within $MINE_TIMEOUT s (raise MINE_TIMEOUT, or set ETHASH_DIR to a directory that already holds the epoch-0 DAG)"
	if [ "$SECONDS" -ge "$next_note" ]; then
		head=$(block_number "$GVBC_HTTP_PORT")
		dag=
		if [ "$head" -lt 1 ]; then # the epoch-0 DAG is ready once block 1 is mined
			dag=$(grep -o 'Generating DAG in progress.*epoch=0 percentage=[0-9]*' "$TMP_DIR/gvbc.log" | tail -n 1 | grep -o '[0-9]*$' || true)
		fi
		log "  gvbc head: block $head${dag:+, epoch-0 DAG at $dag%}"
		next_note=$((SECONDS + 15))
	fi
	sleep 2
done
log "gvbc head: block $(block_number "$GVBC_HTTP_PORT")"

# 4b. ovbc imports the mined blocks.
deadline=$((SECONDS + SYNC_TIMEOUT))
until [ "$(block_number "$OVBC_HTTP_PORT")" -ge "$MIN_BLOCKS" ]; do
	check_alive
	[ "$SECONDS" -lt "$deadline" ] || fail "ovbc did not import block #$MIN_BLOCKS within $SYNC_TIMEOUT s (it is at $(block_number "$OVBC_HTTP_PORT"))"
	sleep 1
done
log "ovbc head: block $(block_number "$OVBC_HTTP_PORT")"

# 4c. Same hash for every block from the genesis to MIN_BLOCKS.
for ((n = 0; n <= MIN_BLOCKS; n++)); do
	gvbc_hash=$(block_hash "$GVBC_HTTP_PORT" "$n")
	ovbc_hash=$(block_hash "$OVBC_HTTP_PORT" "$n")
	if [ -z "$gvbc_hash" ] || [ "$gvbc_hash" != "$ovbc_hash" ]; then
		fail "block #$n differs: gvbc '${gvbc_hash}', ovbc '${ovbc_hash}'"
	fi
	log "block #$n $gvbc_hash (same on both)"
done

log "PASS: gvbc and ovbc agree on the VirBiCoin Testnet (chain ID $NETWORK_ID) from the genesis block to block #$MIN_BLOCKS"
