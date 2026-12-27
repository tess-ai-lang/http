# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Current state

Tess.Http is implemented as a Tess L2 plugin (`tess_http`) providing an HTTP/1.1 plugin built on top of the Tess.Net `.tlb` plugin. Source is at `src/http/`:

- `src/http/http.tess` — pure protocol layer (URL encode/decode/parse/build, status codes/methods, headers, request/response build & parse, chunked, base64, Basic Auth). No network dependency; directly unit-tested.
- `src/http/client.tess` — HTTP client over `plugin::tess_net` (connect/send/read response, `request`/`request_url`, `get`/`post`/`put`/`patch`/`delete`/`head`). Rejects `https` with `unsupported scheme`.
- `src/http/server.tess` — server helpers (listen/accept/read request/write response/respond/close).
- `src/http/tess.http.tess` — plugin root module and flat FFI export layer (88 exports). Metadata: `package_name` = `tess.http`, `package_version` = `0.1.4`, `package_platform` = `win-x64`/`posix-x64`.

Tests: `tests/http_protocol_test.tess` (`tessc test`) and `tests/http_plugin_smoke.tess` (`tessc run`, single-thread loopback). Examples: `examples/` with its own `tess.toml`, `build.ps1`, `src/main.tess` and `README.md`.

Memory note: `src/http/http.tess` avoids allocating runtime `trim`/`to_lower`/`split` results and `[String]` arrays in hot paths; builders with early-return validation are split from no-early-return composition helpers so tessc 0.6.18 inserts String releases. Read paths (`impl_read_request`, `impl_read_response`) use single-exit loops, first-chunk direct assignment and range header scanning (`header_get_in_range`/`content_length_in_range`/`is_chunked_headers_in_range`) without slicing the whole header block. 0.1.3 adds zero-String native-buffer read exports (`buffer_alloc`/`buffer_free`/`server_read_request_into`/`client_read_response_into`) built on `tess_net` (`stream_read_text_into`) with unsafe `load_u8` header/chunked scanning (`native_header_end`/`native_content_length`/`native_is_chunked`/`native_chunked_complete`); existing read/write paths go through `tess_net` text passthrough exports (`stream_read_text_timeout` / `stream_write_all_text`); root exports pass `&String`/`&[UInt8]` borrows straight through (no `plugin_copy_*` copies); write paths no longer enforce `timeout_ms`. 0.1.4 bumps the static `tess_net` dependency to 0.1.3 (close exports `free_mem` the handle control block; closed handles become invalid), makes internal header helpers borrow `&String` (builders pass `headers`/`body` through without entry copies), keeps incremental `+` assembly in `compose_response`/`compose_request` (probe showed hoisting copies or a single `format(...)` retains ~110 B more per `server_respond`), scans request-line tokens in one copy (`request_token_span`), and adds zero-String export `request_line_into(request, dst, dst_cap)` writing `method + "\n" + path` into a caller native buffer. See README「内存与释放优化（0.1.4）」and earlier sections.
Toolchain: `tessc 0.6.20` on PATH (report baseline 0.6.18); reference sibling repo `../net` (Tess.Net) for L2 plugin conventions and the `tess.net` `.tlb` dependency packed at `libs/tess.net.0.1.3.tlb`.

## Important constraints

- **Plugin dependency is a static `.tlb` merge**: `client.tess`/`server.tess` use `import plugin::tess_net;` and root `tess.toml` declares `[plugins.tess_net] tlb = "libs/tess.net.0.1.3.tlb"`, `export = "static"` (tessc 0.6.18 merges net sources into `src/deps/tess_net/`). `build.ps1` copies the HTTP sources and the net `.tlb` into a temp staging dir (net `.tlb` under `libs/`, manifest with only `[plugins.tess_net]`) so `-SourceDir`/`-NetTlb` and POSIX overrides work without touching the repo manifest; the repo manifest must keep `.tlb` paths free of `..`. The produced `tess.http.<version>.tlb` is self-contained.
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

# Build self-contained plugin .tlb (stages sources + libs/tess.net.0.1.3.tlb, merges tess_net statically)
powershell -File build.ps1
powershell -File build.ps1 -OutputDir examples      # also place tlb in examples/

# Plugin export smoke test (run from repo root; requires dist/tess.http.0.1.4.tlb)
tessc run tests/http_plugin_smoke.tess

# Examples (see examples/README.md)
powershell -File build.ps1 -OutputDir examples/libs
cd examples && tessc build --plugin-mode=dynamic -o dist/tess_http_examples.exe src/main.tess && ./dist/tess_http_examples.exe demo
examples/dist/tess_http_examples.exe url-encode "a b/c"
examples/dist/tess_http_examples.exe parse-url "http://example.com:8080/a?x=1#f"

# Static checks
tessc check src/http/http.tess
tessc fmt --check src/http tests examples/src
```

`build.ps1` (repo root) parameters: `-SourceDir src/http`, `-OutputDir dist`, `-Platform win|posix`, `-NetTlb libs/tess.net.0.1.3.tlb`. POSIX builds need a posix-target `tess.net` `.tlb` (build with `../net/deploy/build.ps1 -Platform posix` and pass it via `-NetTlb`) and swap the packaged `package_platform` literal to `posix-x64` in staging.

## Layout and conventions

- Package name `tess_http`, plugin alias `tess_http`, artifact `tess.http.<version>.tlb`, sources under `src/http/`.
- Root `tess.toml`: `[package]`, `[lib]` (`kind="cdylib"`, `root="src/http/tess.http.tess"`), `[lib.exports]` (symbols `tess_http_<fn>`), `[build] plugin-mode="static"`, `[plugins.tess_http] tlb = "dist/tess.http.0.1.4.tlb"`. When adding/removing a `pub fn` in the root module, keep `[lib.exports]` in sync.
- Error messages use category prefixes (`invalid argument:`, `protocol error:`, `unsupported scheme:`, `timeout:`, `closed:`) matched by `is_*` export predicates.
- Keep `http.tess` free of net imports so protocol tests run without building the plugin.
- `.gitignore` spells the packaging dir `deploy/debain/packages` (not `debian`); keep consistent if relying on it.
- `.claude/skills/eazy-rag-*` target EAZY.RAG project **Tess.Http** (project ID 17).
