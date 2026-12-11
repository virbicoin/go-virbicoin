# Security Policy

`gvbc`, the Go client in this repository, is consensus-critical software for the
VirBiCoin network (chain ID 329). A single node-level bug can halt the chain,
split it, corrupt state, or expose user funds. We take security reports
seriously and ask that you disclose them to us **privately** so a fix can ship
before the problem becomes public.

## Supported Versions

Security fixes are released against the latest published version. Always run the
[most recent release](https://github.com/virbicoin/go-virbicoin/releases/latest).

| Version                  | Supported                                               |
| ------------------------ | ------------------------------------------------------- |
| Latest `v1.10.x` release | :white_check_mark:                                      |
| Latest `v1.9.x` release  | :white_check_mark: until the network has moved to v1.10 |
| Older releases           | :x:                                                     |

`gvbc` and the Rust client
[`ovbc`](https://github.com/virbicoin/open-virbicoin) implement the same chain,
so a consensus-affecting fix is normally released for both clients together.

## Reporting a Vulnerability

**Do not open a public issue, pull request, or discussion for a security
problem, and do not disclose it in chat or on social media before a fix is
available.** Public disclosure of a consensus or networking bug puts the whole
network and its users at risk.

Report privately through either channel:

1. **GitHub Security Advisories (preferred).** Open the repository's
   [**Security** tab → **Report a vulnerability**](https://github.com/virbicoin/go-virbicoin/security/advisories/new).
   This creates a private advisory visible only to you and the maintainers,
   where we can discuss the issue, develop a fix, and later publish a
   coordinated advisory.
2. **Email.** If you cannot use GitHub, write to
   [security@virbicoin.com](mailto:security@virbicoin.com). The project does
   not publish a PGP key, so email is not end-to-end encrypted: for details
   that must stay confidential, use the GitHub channel above or ask in your
   first message for another way to send them.

Please include as much of the following as you can:

- the client version (`gvbc version`), OS, and architecture;
- a description of the issue and its security impact (chain halt, consensus
  split, state corruption, remote crash, key or fund exposure, …);
- the affected component (`consensus/ethash`, core state transition, `p2p`,
  RPC, key handling, …);
- steps, a script, or a test case that reproduces it; and
- any suggested fix or mitigation.

### What to expect

- We aim to acknowledge a report within a few business days.
- We will confirm the issue, agree on a severity and a disclosure timeline with
  you, and keep you updated while a fix is prepared.
- With your consent we will credit you in the published advisory. There is no
  paid bug bounty at this time.

## Especially sensitive areas

Because this is a blockchain client, the following classes of bug are the
highest priority and must always be reported privately rather than filed in the
open:

- **Consensus / validation** — anything that could make nodes disagree on the
  canonical chain: block-reward accounting and the reduction schedule
  (`consensus/ethash`), difficulty calculation, the EIP-2124 fork ID
  (`core/forkid`), fork scheduling in `params`, or genesis. These must stay in
  lock-step with `ovbc`; a divergence is a chain split.
- **Cryptography** — signing, key derivation and storage (`accounts`,
  `signer`), and the secp256k1 and hashing code.
- **Networking / remotely triggerable** — the `p2p` stack and the `eth` / `les`
  protocols, and any JSON-RPC path reachable by a remote peer or caller,
  including panics, crashes, and resource-exhaustion (DoS) vectors.

## Audit reports

This repository is a fork of
[go-ethereum](https://github.com/ethereum/go-ethereum). The PDFs under
[`docs/audits`](https://github.com/virbicoin/go-virbicoin/tree/main/docs/audits)
are the **upstream go-ethereum / Parity audit reports**, inherited with the code
and kept for historical reference only. They reviewed upstream components on the
dates shown — not VirBiCoin:

| Scope                     | Date       | Report                                                                                             |
| ------------------------- | ---------- | -------------------------------------------------------------------------------------------------- |
| `geth` (Truesec)          | 2017-04-25 | [PDF](https://github.com/virbicoin/go-virbicoin/blob/main/docs/audits/2017-04-25_Geth-audit_Truesec.pdf)        |
| `clef` (NCC Group)        | 2018-09-14 | [PDF](https://github.com/virbicoin/go-virbicoin/blob/main/docs/audits/2018-09-14_Clef-audit_NCC.pdf)            |
| Discv5 (Least Authority)  | 2019-10-15 | [PDF](https://github.com/virbicoin/go-virbicoin/blob/main/docs/audits/2019-10-15_Discv5_audit_LeastAuthority.pdf) |
| DiscV5 (Cure53)           | 2020-01-24 | [PDF](https://github.com/virbicoin/go-virbicoin/blob/main/docs/audits/2020-01-24_DiscV5_audit_Cure53.pdf)       |

VirBiCoin-specific changes — the chain parameters, the block-reward reduction
schedule, the Miche difficulty-bomb removal, the bootnode list, and branding —
have **not** been independently audited. Review the code yourself before relying
on it.
