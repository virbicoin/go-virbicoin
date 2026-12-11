# Support setting various labels on the final image
ARG COMMIT=""
ARG VERSION=""
ARG BUILDNUM=""

# Build Gvbc in a stock Go builder container
FROM golang:1.27-alpine as builder

RUN apk add --no-cache gcc musl-dev linux-headers git

# Get dependencies - will also be cached if we won't change go.mod/go.sum
COPY go.mod /go-virbicoin/
COPY go.sum /go-virbicoin/
RUN cd /go-virbicoin && go mod download

ADD . /go-virbicoin
RUN cd /go-virbicoin && go run build/ci.go install -static ./cmd/gvbc

# Pull Gvbc into a second stage deploy alpine container
FROM alpine:latest

RUN apk add --no-cache ca-certificates
COPY --from=builder /go-virbicoin/build/bin/gvbc /usr/local/bin/

EXPOSE 8329 8330 28329 28329/udp
ENTRYPOINT ["gvbc"]

# Add some metadata labels to help programatic image consumption
ARG COMMIT=""
ARG VERSION=""
ARG BUILDNUM=""

LABEL commit="$COMMIT" version="$VERSION" buildnum="$BUILDNUM"
