# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Current state

Tess.Http is implemented as a Tess L2 plugin (`tess_http`) providing an HTTP/1.1 plugin built on top of the Tess.Net `.tlb` plugin. Source is at `src/http/`:

- `src/http/http.tess` — pure protocol layer (URL encode/decode/parse/build, status codes/methods, headers, request/response build & parse, chunked, base64, Basic Auth). No network dependency; directly unit-tested.
- `src/http/client.tess` — HTTP client over `plugin::tess_net` (plaintext) and `tls.tess` (`https`); connect/send/read response, `request`/`request_url`, `get`/`post`/`put`/`patch`/`delete`/`head`. `request_url` and the convenience verbs support `http` and `https` (TLS, default port 443); other schemes return `unsupported scheme`.
- `src/http/server.tess` — server helpers (listen/accept/read request/write response/respond/close).
- `src/http/tls.tess` — platform-independent TLS client stream layer (`impl_connect`/`impl_read`/`impl_write_all`/`impl_close`) with handle control blocks, strict certificate-chain + hostname verification via OpenSSL 3 (`tls:` error prefix).
- `src/http/tls_win.tess` / `src/http/tls_posix.tess` — TLS platform backends (Windows: `libssl-3-x64.dll`/`libcrypto-3-x64.dll` + `ws2_32` + `kernel32`; POSIX: `libssl.so.3`/`libcrypto.so.3` + libc). `tls.tess` imports `tls_win.tess`; POSIX builds replace it with `tls_posix.tess` in staging (same pattern as `tess_net`).
- `src/http/tls_common.tess` — shared native memory/byte/C-string helpers and IP-literal detection for TLS modules.
- `src/http/tess.http.tess` — plugin root module and flat FFI export layer (88 exports). Metadata: `package_name` = `tess.http`, `package_version` = `0.2.0`, `package_platform` = `win-x64`/`posix-x64`.

Tests: `tests/http_protocol_test.tess` (`tessc test`), `tests/http_plugin_smoke.tess` (`tessc run`, single-thread loopback + offline HTTPS error checks), and optional `tests/http_https_live.tess` (`tessc run`, hits `https://example.com/`; needs network + OpenSSL 3 runtime). Examples: `examples/` with its own `tess.toml`, `build.ps1`, `src/main.tess` and `README.md`.

Toolchain: `tessc 0.6.14` on PATH (built/verified with 0.6.20); reference sibling repo `../net` (Tess.Net) for L2 plugin conventions and the `tess.net` `.tlb` dependency packed at `libs/tess.net.0.1.0.tlb`. HTTPS needs OpenSSL 3 runtime libraries: `libssl-3-x64.dll` + `libcrypto-3-x64.dll` on Windows (exe directory or PATH) and `libssl.so.3` + `libcrypto.so.3` on POSIX.

## Important constraints

- **TLS runtime dependency is OpenSSL 3 via `extern` FFI**: `tls_win.tess` binds `libssl-3-x64.dll`/`libcrypto-3-x64.dll`, `tls_posix.tess` binds `libssl.so.3`/`libcrypto.so.3`. Certificate verification is always strict (system/default CA bundle + `SSL_CTX_set_verify(SSL_VERIFY_PEER)` + `SSL_set1_host` for DNS names or `X509_VERIFY_PARAM_set1_ip_asc` for IP literals); no insecure skip-verify toggle. Windows CA lookup checks OpenSSL default paths, `SSL_CERT_FILE`, paths relative to the loaded `libssl-3-x64.dll` (`..\etc\ssl\cert.pem`, `..\etc\ssl\certs\ca-bundle.crt`, ...), and Git for Windows locations.
- **Plugin dependency is a static `.tlb` merge**: `client.tess`/`server.tess` use `import plugin::tess_net;` and root `tess.toml` declares `[plugins.tess_net] tlb = "libs/tess.net.0.1.0.tlb"`, `export = "static"` (tessc 0.6.14 merges net sources into `src/deps/tess_net/`). `build.ps1` copies the HTTP sources and the net `.tlb` into a temp staging dir (net `.tlb` under `libs/`, manifest with only `[plugins.tess_net]`) so `-SourceDir`/`-NetTlb` and POSIX overrides work without touching the repo manifest; the repo manifest must keep `.tlb` paths free of `..`. The produced `tess.http.<version>.tlb` is self-contained.
- **FFI-safe export types only**: `&String`, `&[UInt8]`, `String`, `[UInt8]`, `Int`, `Bool`, `Unit`, `Result<String|Int|Unit, Error>`. `Result<[UInt8], Error>` is rejected (`E9002`), and structs/enums are not exported types.
- **Function parameters must not share the function's name** (e.g. `fn request(request: &String)` breaks plugin/static builds with `undefined function`); use distinct names like `request_text`.
- **No borrowing of temporaries or local ref bindings**: `&T` is only valid as a function argument on a local variable/field (`&"literal"` fails MIR lowering). Bind literals to locals first. `tessc` uses `format(...)`, not Rust-style `format!(...)`.
- Host calls to plugin exports all return `Result<T, Error>` regardless of the plugin function's declared return type; unwrap with `?` or `match`.
- **Host-side plugin dependency materialization is incomplete in tessc 0.6.14**: root `tess.toml` declares both `tess_http` and `tess_net`, so `tessc run tests/http_plugin_smoke.tess` works; `examples/tess.toml` only declares `tess_http`, so `examples/build.ps1` (static) fails with `E9005 unknown plugin tess_net`. Verify examples with dynamic mode from `examples/`: `tessc build --plugin-mode=dynamic -o dist/tess_http_examples.exe src/main.tess`.
- `.mcp.json` is gitignored and holds an auth token — never commit it.
- Build artifacts are ignored: `dist/`, `examples/*.tlb`, `examples/dist/`, `*.exe`; staging is always in a temp dir and never written to the repo.

## Commands

```bash
# Protocol unit tests (no plugin build needed)
tessc test tests/http_protocol_test.tess

# Build self-contained plugin .tlb (stages sources + libs/tess.net.0.1.0.tlb, merges tess_net statically)
powershell -File build.ps1
powershell -File build.ps1 -OutputDir examples      # also place tlb in examples/

# Plugin export smoke test (run from repo root; requires dist/tess.http.0.2.0.tlb)
tessc run tests/http_plugin_smoke.tess

# Optional live HTTPS test (needs network + OpenSSL 3 runtime libraries)
tessc run tests/http_https_live.tess

# Examples (tessc 0.6.14 static host build hits the pending host-side dep gap; use dynamic mode for now)
powershell -File build.ps1 -OutputDir examples
powershell -File build.ps1 -OutputDir examples/libs
powershell -File examples/build.ps1
./examples/dist/tess_http_examples.exe demo
./examples/dist/tess_http_examples.exe url-encode "a b/c"
./examples/dist/tess_http_examples.exe parse-url "http://example.com:8080/a?x=1#f"
./examples/dist/tess_http_examples.exe https-get https://example.com/ 15000

# Static checks
tessc check src/http/http.tess
tessc fmt --check src/http tests examples/src
```

`build.ps1` (repo root) parameters: `-SourceDir src/http`, `-OutputDir dist`, `-Platform win|posix`, `-NetTlb libs/tess.net.0.1.0.tlb`. POSIX builds need a posix-target `tess.net` `.tlb` (build with `../net/deploy/build.ps1 -Platform posix` and pass it via `-NetTlb`), replace the staged `tls_win.tess` with `tls_posix.tess`, and swap the packaged `package_platform` literal to `posix-x64` in staging. POSIX TLS backend is written for Linux x86-64/glibc but is not runtime-verified on Windows hosts.

## Layout and conventions

- Package name `tess_http`, plugin alias `tess_http`, artifact `tess.http.<version>.tlb`, sources under `src/http/`.
- Root `tess.toml`: `[package]`, `[lib]` (`kind="cdylib"`, `root="src/http/tess.http.tess"`), `[lib.exports]` (symbols `tess_http_<fn>`), `[build] plugin-mode="static"`, `[plugins.tess_http] tlb = "dist/tess.http.0.2.0.tlb"`. When adding/removing a `pub fn` in the root module, keep `[lib.exports]` in sync.
- Error messages use category prefixes (`invalid argument:`, `protocol error:`, `unsupported scheme:`, `timeout:`, `closed:`, `tls:`) matched by `is_*` export predicates (`is_tls` for TLS handshake/certificate/read-write failures).
- Keep `http.tess` free of net imports so protocol tests run without building the plugin.
- `.gitignore` spells the packaging dir `deploy/debain/packages` (not `debian`); keep consistent if relying on it.
- `.claude/skills/eazy-rag-*` target EAZY.RAG project **Tess.Http** (project ID 17).
