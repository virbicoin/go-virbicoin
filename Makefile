# This Makefile is meant to be used by people that do not usually work
# with Go source code. If you know what GOPATH is then you probably
# don't need to bother with make.

.PHONY: gvbc android ios evm all test clean
.PHONY: goreleaser-install goreleaser-release goreleaser-build goreleaser-archive goreleaser-full

GOBIN = ./build/bin
GO ?= latest
GORUN = env GO111MODULE=on go run

gvbc:
	$(GORUN) build/ci.go install ./cmd/gvbc
	@echo "Done building."
	@echo "Run \"$(GOBIN)/gvbc\" to launch gvbc."

all:
	$(GORUN) build/ci.go install

android:
	$(GORUN) build/ci.go aar --local
	@echo "Done building."
	@echo "Import \"$(GOBIN)/geth.aar\" to use the library."
	@echo "Import \"$(GOBIN)/geth-sources.jar\" to add javadocs"
	@echo "For more info see https://stackoverflow.com/questions/20994336/android-studio-how-to-attach-javadoc"

ios:
	$(GORUN) build/ci.go xcode --local
	@echo "Done building."
	@echo "Import \"$(GOBIN)/Geth.framework\" to use the library."

test: all
	$(GORUN) build/ci.go test

lint: ## Run linters.
	$(GORUN) build/ci.go lint

clean:
	env GO111MODULE=on go clean -cache
	rm -fr build/_workspace/pkg/ $(GOBIN)/*

# The devtools target installs tools required for 'go generate'.
# You need to put $GOBIN (or $GOPATH/bin) in your PATH to use 'go generate'.

devtools:
	env GOBIN= go install golang.org/x/tools/cmd/stringer@latest
	env GOBIN= go install github.com/fjl/gencodec@latest
	env GOBIN= go install github.com/golang/protobuf/protoc-gen-go@latest
	env GOBIN= go install ./cmd/abigen
	@type "solc" 2> /dev/null || echo 'Please install solc'
	@type "protoc" 2> /dev/null || echo 'Please install protoc'

# Release builds with GoReleaser v2 (see .goreleaser.yaml and build/release.sh).

goreleaser-install:
	go install github.com/goreleaser/goreleaser/v2@latest

goreleaser-release:
	goreleaser release --clean

goreleaser-build:
	goreleaser build --clean --snapshot

goreleaser-archive:
	goreleaser release --clean --skip=publish

goreleaser-full:
	goreleaser release --clean
