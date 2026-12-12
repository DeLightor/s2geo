# s2geo

> **Status: M0 Scaffold** — Local toolchain lock, multi-backend build/test scaffold, pinned Go `golang/geo` differential oracle smoke harness, and repository hygiene gates are initialized. Core S2 geometry packages (`math`, `projection`, `cellid`, `cell`, `cellunion`, `region`, `coverer`) will be implemented in M1–M4.

Pure-MoonBit S2 spherical grid indexing and region covering library derived from the open-source S2 geometry project (pinned Go reference baseline: `github.com/golang/geo` commit `060cd74ed0c3091d6976a8b79cdc9b7313294aa4`).

> **Namespace Notice**: `moon.mod` currently uses the local placeholder module name `delightor/s2geo`. Before publishing to `mooncakes.io`, confirm the final registered `<owner>` namespace and update `moon.mod`.

## Local Verification (M0)

```bash
moon version --all
moon fmt --check
moon check --deny-warn --target native
moon build --target native
moon test --target native
moon test --target js
moon test --target wasm-gc
```

Go reference oracle smoke test (excluded from `mooncakes.io` packages via `.moonignore`):

```bash
cd tools/s2-oracle-go
go mod verify
go test ./...
```

## Attribution & License

- Licensed under the **Apache License, Version 2.0** (see [LICENSE](./LICENSE)).
- Upstream reference details, scope boundaries, and Apache-2.0 Section 6 trademark notices are documented in [THIRD_PARTY.md](./THIRD_PARTY.md).
- Pinned toolchain versions and archive hashes are recorded in [toolchain.lock](./toolchain.lock); upstream baseline metadata is recorded in [tools/upstream.lock](./tools/upstream.lock).
