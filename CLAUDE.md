# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Current state

Tess.Http is implemented as a Tess L2 plugin (`tess_http`) providing an HTTP/1.1 plugin built on top of the Tess.Net `.tlb` plugin. Source is at `src/http/`:

- `src/http/http.tess` — pure protocol layer (URL encode/decode/parse/build, status codes/methods, headers, request/response build & parse, chunked, base64, Basic Auth). No network dependency; directly unit-tested.
- `src/http/client.tess` — HTTP client over `net/tess.net.tess` (connect/send/read response, `request`/`request_url`, `get`/`post`/`put`/`patch`/`delete`/`head`). Rejects `https` with `unsupported scheme`.
- `src/http/server.tess` — server helpers (listen/accept/read request/write response/respond/close).
- `src/http/tess.http.tess` — plugin root module and flat FFI export layer (83 exports). Metadata: `package_name` = `tess.http`, `package_version` = `0.1.0`, `package_platform` = `win-x64`/`posix-x64`.

Tests: `tests/http_protocol_test.tess` (`tessc test`) and `tests/http_plugin_smoke.tess` (`tessc run`, single-thread loopback). Examples: `examples/` with its own `tess.toml`, `build.ps1`, `src/main.tess` and `README.md`.

Toolchain: `tessc 0.6.10` on PATH; reference sibling repo `../net` (Tess.Net) for L2 plugin conventions and the `tess.net` `.tlb` dependency.

## Important constraints

- **Nested plugin imports are unsupported**: inside a plugin source, `import plugin::tess_net` fails with `E9005 unknown plugin` (tessc 0.6.10). `deploy/build.ps1` therefore unpacks `src/*.tess` from the `tess.net` `.tlb` into a staging `src/http/net/` and the net-backed modules import `"net/tess.net.tess" as net;` as a regular module. The produced `tess.http.<version>.tlb` is self-contained.
- **FFI-safe export types only**: `&String`, `&[UInt8]`, `String`, `[UInt8]`, `Int`, `Bool`, `Unit`, `Result<String|Int|Unit, Error>`. `Result<[UInt8], Error>` is rejected (`E9002`), and structs/enums are not exported types.
- **Function parameters must not share the function's name** (e.g. `fn request(request: &String)` breaks plugin/static builds with `undefined function`); use distinct names like `request_text`.
- **No borrowing of temporaries or local ref bindings**: `&T` is only valid as a function argument on a local variable/field (`&"literal"` fails MIR lowering). Bind literals to locals first. `tessc` uses `format(...)`, not Rust-style `format!(...)`.
- Host calls to plugin exports all return `Result<T, Error>` regardless of the plugin function's declared return type; unwrap with `?` or `match`.
- `.mcp.json` is gitignored and holds an auth token — never commit it.
- Build artifacts are ignored: `dist/`, `examples/*.tlb`, `examples/dist/`, `*.exe`, `src/http/net/` is never written to the repo (staging is in a temp dir).

## Commands

```bash
# Protocol unit tests (no plugin build needed)
tessc test tests/http_protocol_test.tess

# Build self-contained plugin .tlb (unpacks ../net/dist/tess.net.0.1.0.tlb into temp staging)
powershell -File deploy/build.ps1
powershell -File deploy/build.ps1 -OutputDir examples      # also place tlb in examples/

# Plugin export smoke test (run from repo root; requires dist/tess.http.0.1.0.tlb)
tessc run tests/http_plugin_smoke.tess

# Examples
powershell -File examples/build.ps1
examples/dist/tess_http_examples.exe demo
examples/dist/tess_http_examples.exe url-encode "a b/c"
examples/dist/tess_http_examples.exe parse-url "http://example.com:8080/a?x=1#f"

# Static checks
tessc check src/http/http.tess
tessc fmt --check src/http tests examples/src
```

`deploy/build.ps1` parameters: `-SourceDir src/http`, `-OutputDir dist`, `-Platform win|posix`, `-NetTlb ../net/dist/tess.net.0.1.0.tlb`. POSIX builds need a posix-target `tess.net` `.tlb` (build with `../net/deploy/build.ps1 -Platform posix`) and swap the packaged `package_platform` literal to `posix-x64` in staging.

## Layout and conventions

- Package name `tess_http`, plugin alias `tess_http`, artifact `tess.http.<version>.tlb`, sources under `src/http/`.
- Root `tess.toml`: `[package]`, `[lib]` (`kind="cdylib"`, `root="src/http/tess.http.tess"`), `[lib.exports]` (symbols `tess_http_<fn>`), `[build] plugin-mode="static"`, `[plugins.tess_http] tlb = "dist/tess.http.0.1.0.tlb"`. When adding/removing a `pub fn` in the root module, keep `[lib.exports]` in sync.
- Error messages use category prefixes (`invalid argument:`, `protocol error:`, `unsupported scheme:`, `timeout:`, `closed:`) matched by `is_*` export predicates.
- Keep `http.tess` free of net imports so protocol tests run without staging net sources.
- `.gitignore` spells the packaging dir `deploy/debain/packages` (not `debian`); keep consistent if relying on it.
- `.claude/skills/eazy-rag-*` target EAZY.RAG project **Tess.Http** (project ID 17).
