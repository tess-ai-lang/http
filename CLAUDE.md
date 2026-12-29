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
- `src/http/tess.http.tess` — plugin root module and flat FFI export layer (93 exports). Metadata: `package_name` = `tess.http`, `package_version` = `0.2.2`, `package_platform` = `win-x64`/`posix-x64`.

Tests: `tests/http_protocol_test.tess` (`tessc test`), `tests/tls_common_test.tess` (`tessc test`, `tls_common.tess` pure helpers), `tests/http_plugin_smoke.tess` (`tessc run`, single-thread loopback + offline HTTPS error checks), and optional `tests/http_https_live.tess` (`tessc run`, hits `https://example.com/`; needs network + OpenSSL 3 runtime). Examples: `examples/` with its own `tess.toml`, `build.ps1`, `src/main.tess` and `README.md`.

Memory note: `src/http/http.tess` avoids allocating runtime `trim`/`to_lower`/`split` results and `[String]` arrays in hot paths; builders with early-return validation are split from no-early-return composition helpers so tessc 0.6.18 inserts String releases. Read paths (`impl_read_request`, `impl_read_response`) use single-exit loops, first-chunk direct assignment and range header scanning (`header_get_in_range`/`content_length_in_range`/`is_chunked_headers_in_range`) without slicing the whole header block. 0.1.3 adds zero-String native-buffer read exports (`buffer_alloc`/`buffer_free`/`server_read_request_into`/`client_read_response_into`) built on `tess_net` (`stream_read_text_into`) with unsafe `load_u8` header/chunked scanning (`native_header_end`/`native_content_length`/`native_is_chunked`/`native_chunked_complete`); existing read/write paths go through `tess_net` text passthrough exports (`stream_read_text_timeout` / `stream_write_all_text`); root exports pass `&String`/`&[UInt8]` borrows straight through (no `plugin_copy_*` copies); write paths no longer enforce `timeout_ms`. 0.1.4 bumps the static `tess_net` dependency to 0.1.3 (close exports `free_mem` the handle control block; closed handles become invalid), makes internal header helpers borrow `&String` (builders pass `headers`/`body` through without entry copies), keeps incremental `+` assembly in `compose_response`/`compose_request` (probe showed hoisting copies or a single `format(...)` retains ~110 B more per `server_respond`), scans request-line tokens in one copy (`request_token_span`), and adds zero-String export `request_line_into(request, dst, dst_cap)` writing `method + "\n" + path` into a caller native buffer. 0.2.0 adds HTTPS/TLS on top of the 0.1.4 base: `tls.tess` + `tls_win.tess`/`tls_posix.tess`/`tls_common.tess` implement the TLS client stream layer, `client.tess` `impl_request_url` handles `https` via TLS (default port 443), and the root exports add `is_tls` + `tls_connect`/`tls_send`/`tls_read`/`tls_close` (93 exports). 0.2.1 fixes the tailor-search report (`tailor/doc/报告/20261229/tailor-search超时与静默无输出根因分析报告.md`): `tls_win.tess`/`tls_posix.tess` wrap every C `int`-returning extern call in `common::sign_extend_i32` (`SSL_read`/`SSL_write` returning -1 had become 4294967295 and crashed `buffer_to_bytes`), `tls.tess::impl_read`/`impl_write_all` bound-check `rc` against buffer/remaining size, `tls_win.tess` adds `select_connect_wait` (writefds+exceptfds, reports real `SO_ERROR` instead of timing out on refused connects), both backends share a connect deadline budget across addresses, and the static `tess_net` dependency is bumped to 0.1.4 (`libs/tess.net.0.1.4.tlb`). 0.2.2 is a version bump (`package_version` / `default_user_agent` = `tess.http/0.2.2`, `examples/libs/tess.http.0.2.2.tlb`); root `tess.toml` resolves `tess_net` through `plugins_dir` (`tess.net/0.1.4/tess.net.0.1.4.tlb`). See README「版本（0.2.2）」「修复（0.2.1）」「HTTPS / TLS（0.2.0）」and「内存与释放优化（0.1.4）」.
Toolchain: `tessc 0.6.20` on PATH (report baseline 0.6.18); reference sibling repo `../net` (Tess.Net) for L2 plugin conventions and the `tess.net` `.tlb` dependency packed at `libs/tess.net.0.1.4.tlb`. HTTPS needs OpenSSL 3 runtime libraries: `libssl-3-x64.dll` + `libcrypto-3-x64.dll` on Windows (exe directory or PATH) and `libssl.so.3` + `libcrypto.so.3` on POSIX.

## Important constraints

- **TLS runtime dependency is OpenSSL 3 via `extern` FFI**: `tls_win.tess` binds `libssl-3-x64.dll`/`libcrypto-3-x64.dll`, `tls_posix.tess` binds `libssl.so.3`/`libcrypto.so.3`. Certificate verification is always strict (system/default CA bundle + `SSL_CTX_set_verify(SSL_VERIFY_PEER)` + `SSL_set1_host` for DNS names or `X509_VERIFY_PARAM_set1_ip_asc` for IP literals); no insecure skip-verify toggle. Windows CA lookup checks OpenSSL default paths, `SSL_CERT_FILE`, paths relative to the loaded `libssl-3-x64.dll` (`..\etc\ssl\cert.pem`, `..\etc\ssl\certs\ca-bundle.crt`, ...), and Git for Windows locations.
- **Plugin dependency is a static `.tlb` merge**: `client.tess`/`server.tess` use `import plugin::tess_net;` and root `tess.toml` declares `[plugins.tess_net] tlb = "libs/tess.net.0.1.4.tlb"`, `export = "static"` (tessc 0.6.18 merges net sources into `src/deps/tess_net/`). `build.ps1` copies the HTTP sources and the net `.tlb` into a temp staging dir (net `.tlb` under `libs/`, manifest with only `[plugins.tess_net]`) so `-SourceDir`/`-NetTlb` and POSIX overrides work without touching the repo manifest; the repo manifest must keep `.tlb` paths free of `..`. The produced `tess.http.<version>.tlb` is self-contained.
- **FFI-safe export types only**: `&String`, `&[UInt8]`, `String`, `[UInt8]`, `Int`, `Bool`, `Unit`, `Result<String|Int|Unit, Error>`. `Result<[UInt8], Error>` is rejected (`E9002`), and structs/enums are not exported types.
- **Function parameters must not share the function's name** (e.g. `fn request(request: &String)` breaks plugin/static builds with `undefined function`); use distinct names like `request_text`.
- **No borrowing of temporaries or local ref bindings**: `&T` is only valid as a function argument on a local variable/field (`&"literal"` fails MIR lowering). Bind literals to locals first. `tessc` uses `format(...)`, not Rust-style `format!(...)`.
- Host calls to plugin exports all return `Result<T, Error>` regardless of the plugin function's declared return type; unwrap with `?` or `match`.
- **Host-side plugin dependency materialization works in tessc 0.6.18**: root `tess.toml` declares both `tess_http` and `tess_net`, so `tessc run tests/http_plugin_smoke.tess` works; `examples/tess.toml` only declares `tess_http` and `examples/build.ps1` (static) now builds successfully (bundles `tess_http` and `tess_net`).
- `.mcp.json` is gitignored and holds an auth token — never commit it.
- Build artifacts are ignored: `dist/`, `examples/*.tlb`, `examples/dist/`, `*.exe`; staging is always in a temp dir and never written to the repo.

## Commands

```bash
# Protocol unit tests (no plugin build needed)
tessc test tests/http_protocol_test.tess

# Build self-contained plugin .tlb (stages sources + libs/tess.net.0.1.4.tlb, merges tess_net statically)
powershell -File build.ps1
powershell -File build.ps1 -OutputDir examples      # also place tlb in examples/

# Plugin export smoke test (run from repo root; requires dist/tess.http.0.2.2.tlb)
tessc run tests/http_plugin_smoke.tess

# Optional live HTTPS test (needs network + OpenSSL 3 runtime libraries)
tessc run tests/http_https_live.tess

# Examples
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

`build.ps1` (repo root) parameters: `-SourceDir src/http`, `-OutputDir dist`, `-Platform win|posix`, `-NetTlb libs/tess.net.0.1.4.tlb`. POSIX builds need a posix-target `tess.net` `.tlb` (build with `../net/deploy/build.ps1 -Platform posix` and pass it via `-NetTlb`), replace the staged `tls_win.tess` with `tls_posix.tess`, and swap the packaged `package_platform` literal to `posix-x64` in staging. POSIX TLS backend is written for Linux x86-64/glibc but is not runtime-verified on Windows hosts.

## Layout and conventions

- Package name `tess_http`, plugin alias `tess_http`, artifact `tess.http.<version>.tlb`, sources under `src/http/`.
- Root `tess.toml`: `[package]`, `[lib]` (`kind="cdylib"`, `root="src/http/tess.http.tess"`), `[lib.exports]` (symbols `tess_http_<fn>`), `[build] plugin-mode="static"`, `[plugins.tess_http] tlb = "dist/tess.http.0.2.2.tlb"`. When adding/removing a `pub fn` in the root module, keep `[lib.exports]` in sync.
- Error messages use category prefixes (`invalid argument:`, `protocol error:`, `unsupported scheme:`, `timeout:`, `closed:`, `tls:`) matched by `is_*` export predicates (`is_tls` for TLS handshake/certificate/read-write failures).
- Keep `http.tess` free of net imports so protocol tests run without building the plugin.
- `.gitignore` spells the packaging dir `deploy/debain/packages` (not `debian`); keep consistent if relying on it.
- `.claude/skills/eazy-rag-*` target EAZY.RAG project **Tess.Http** (project ID 17).
