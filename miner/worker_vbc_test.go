package miner

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/virbicoin/go-virbicoin/consensus/ethash"
	"github.com/virbicoin/go-virbicoin/core/rawdb"
)

// Remote miners are told about their work again if no block and no transaction arrives. They
// may have missed the first notification.
func TestVBCRenewWork(t *testing.T) {
	workCh := make(chan [4]string, 100)
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		var work [4]string
		if err := json.NewDecoder(req.Body).Decode(&work); err != nil {
			t.Errorf("failed to read miner notification: %v", err)
		}
		workCh <- work
	}))
	defer server.Close()

	engine := ethash.NewTester([]string{server.URL}, false)
	defer engine.Close()
	engine.SetThreads(-1) // Nobody solves the work.

	w, _ := newTestWorker(t, ethashChainConfig, engine, rawdb.NewMemoryDatabase(), 0)
	defer w.close()

	w.maxWorkAge = 3 * time.Second
	w.start()

	// The block is announced once without and once with the pending transaction.
	seen := make(map[string]bool)
	for i := 0; i < 2; i++ {
		select {
		case work := <-workCh:
			seen[work[0]] = true
		case <-time.After(2 * time.Second):
			t.Fatal("notification timed out")
		}
	}
	select {
	case work := <-workCh:
		if seen[work[0]] || work[3] != "0x1" {
			t.Fatalf("not a new work for the same block: %v", work)
		}
	case <-time.After(10 * time.Second):
		t.Fatal("the work was not renewed")
	}
}
