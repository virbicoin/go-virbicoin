// Copyright 2021 The go-ethereum Authors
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

package ethstats

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"reflect"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/gorilla/websocket"
)

func TestParseEthstatsURL(t *testing.T) {
	cases := []struct {
		url              string
		node, pass, host string
	}{
		{
			url:  `"debug meowsbits":mypass@ws://mordor.dash.fault.dev:3000`,
			node: "debug meowsbits", pass: "mypass", host: "ws://mordor.dash.fault.dev:3000",
		},
		{
			url:  `"debug @meowsbits":mypass@ws://mordor.dash.fault.dev:3000`,
			node: "debug @meowsbits", pass: "mypass", host: "ws://mordor.dash.fault.dev:3000",
		},
		{
			url:  `"debug: @meowsbits":mypass@ws://mordor.dash.fault.dev:3000`,
			node: "debug: @meowsbits", pass: "mypass", host: "ws://mordor.dash.fault.dev:3000",
		},
		{
			url:  `name:@ws://mordor.dash.fault.dev:3000`,
			node: "name", pass: "", host: "ws://mordor.dash.fault.dev:3000",
		},
		{
			url:  `name@ws://mordor.dash.fault.dev:3000`,
			node: "name", pass: "", host: "ws://mordor.dash.fault.dev:3000",
		},
		{
			url:  `:mypass@ws://mordor.dash.fault.dev:3000`,
			node: "", pass: "mypass", host: "ws://mordor.dash.fault.dev:3000",
		},
		{
			url:  `:@ws://mordor.dash.fault.dev:3000`,
			node: "", pass: "", host: "ws://mordor.dash.fault.dev:3000",
		},
	}

	for i, c := range cases {
		parts, err := parseEthstatsURL(c.url)
		if err != nil {
			t.Fatal(err)
		}
		node, pass, host := parts[0], parts[1], parts[2]

		// unquote because the value provided will be used as a CLI flag value, so unescaped quotes will be removed
		nodeUnquote, err := strconv.Unquote(node)
		if err == nil {
			node = nodeUnquote
		}

		if node != c.node {
			t.Errorf("case=%d mismatch node value, got: %v ,want: %v", i, node, c.node)
		}
		if pass != c.pass {
			t.Errorf("case=%d mismatch pass value, got: %v ,want: %v", i, pass, c.pass)
		}
		if host != c.host {
			t.Errorf("case=%d mismatch host value, got: %v ,want: %v", i, host, c.host)
		}
	}
}

// statsServer starts a websocket server that sends the given messages to the
// node, one at a time, and hands every message it gets back to the test.
func statsServer(t *testing.T, send []string) (*websocket.Conn, chan []byte) {
	t.Helper()
	received := make(chan []byte, 16)
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		upgrader := websocket.Upgrader{}
		conn, err := upgrader.Upgrade(w, r, nil)
		if err != nil {
			t.Errorf("upgrade failed: %v", err)
			return
		}
		defer conn.Close()
		for _, msg := range send {
			if err := conn.WriteMessage(websocket.TextMessage, []byte(msg)); err != nil {
				t.Errorf("send failed: %v", err)
				return
			}
		}
		for {
			_, msg, err := conn.ReadMessage()
			if err != nil {
				return
			}
			received <- msg
		}
	}))
	t.Cleanup(srv.Close)

	conn, _, err := websocket.DefaultDialer.Dial("ws"+strings.TrimPrefix(srv.URL, "http"), nil)
	if err != nil {
		t.Fatalf("dial failed: %v", err)
	}
	t.Cleanup(func() { conn.Close() })
	return conn, received
}

func expectMessage(t *testing.T, received chan []byte, want string) {
	t.Helper()
	select {
	case got := <-received:
		var g, w interface{}
		if err := json.Unmarshal(got, &g); err != nil {
			t.Fatalf("node sent invalid JSON %q: %v", got, err)
		}
		if err := json.Unmarshal([]byte(want), &w); err != nil {
			t.Fatalf("bad expectation %q: %v", want, err)
		}
		if !reflect.DeepEqual(g, w) {
			t.Fatalf("node sent %s, want %s", got, want)
		}
	case <-time.After(5 * time.Second):
		t.Fatalf("node sent nothing, want %s", want)
	}
}

// Tests that the node answers the stats server's own latency pings, and that the
// answers do not get in the way of the history requests and system pings that the
// read loop already handled.
func TestReadLoopAnswersServerPing(t *testing.T) {
	conn, received := statsServer(t, []string{
		`{"emit":["node-ping",{"serverTime":1796988207368}]}`,
		`"primus::ping::1796988207369"`,
		`{"emit":["node-ping",{}]}`,
		`{"emit":["history",{"list":[3,2,1]}]}`,
	})
	s := &Service{node: "vbc-test", pongCh: make(chan struct{}), histCh: make(chan []uint64, 1)}
	go s.readLoop(newConnectionWrapper(conn))

	expectMessage(t, received, `{"emit":["node-pong",{"id":"vbc-test","serverTime":1796988207368}]}`)
	expectMessage(t, received, `"primus::pong::1796988207369"`)
	expectMessage(t, received, `{"emit":["node-pong",{"id":"vbc-test"}]}`)
	select {
	case list := <-s.histCh:
		if !reflect.DeepEqual(list, []uint64{3, 2, 1}) {
			t.Fatalf("history request forwarded as %v, want [3 2 1]", list)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("history request was not forwarded")
	}
}
