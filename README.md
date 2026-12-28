# Tess.Http — Tess 语言 HTTP 协议兼容插件

基于 [Tess.Net](../net)（`tess.net` `.tlb` 插件）构建的 Tess 语言 HTTP 库，以 **L2 插件包** 形式发布，提供 HTTP/1.1 常用子集的客户端、服务端辅助与协议编解码函数：

- **URL**：百分比编码/解码、URL 解析与构建、默认端口、查询参数读取
- **状态码与方法**：标准原因短语、状态类别判定、方法 token 校验
- **头部**：大小写不敏感的读取/判断/设置/删除
- **请求/响应**：完整报文构建与解析（状态行、头块、请求体/响应体）
- **传输编码与认证**：chunked 编解码、Base64 编解码、Basic Auth 头
- **客户端**：连接、发送请求、读取完整响应（Content-Length / chunked / 连接关闭边界），`request`、`request_url`、`get`/`post`/`put`/`patch`/`delete`/`head`
- **HTTPS / TLS**：URL 请求自动按协议选择明文 TCP 或 TLS（默认端口 80 / 443），并提供低层 TLS 流 API（`tls_connect`/`tls_send`/`tls_read`/`tls_close`）；默认使用系统/默认 CA 信任库严格校验证书链与主机名，失败返回 `tls:` 前缀错误
- **服务端辅助**：监听、接受连接、读取请求、写响应、响应构建发送、关闭
- **统一错误处理**：错误消息带类别前缀（`invalid argument:` / `protocol error:` / `unsupported scheme:` / `timeout:` 等），提供 `is_timeout` 等判定函数
- **协议边界**：支持 HTTP/1.1 的 `http` 明文与 `https` TLS；其它协议返回 `unsupported scheme`
- **运行库依赖（HTTPS）**：OpenSSL 3——Windows 需 `libssl-3-x64.dll`、`libcrypto-3-x64.dll`（宿主 exe 同目录或 PATH）；POSIX 需 `libssl.so.3`、`libcrypto.so.3`。CA 查找顺序：OpenSSL 默认路径 / `SSL_CERT_FILE` / 相对于已加载 OpenSSL DLL 的 `..\etc\ssl\cert.pem` 等 / Git for Windows 常见路径（POSIX 另试 `/etc/ssl/certs/ca-certificates.crt` 等）

## 与 Tess.Net 的关系

`client.tess` / `server.tess` 通过 `import plugin::tess_net;` 依赖 Tess.Net 插件，根 `tess.toml` 以 `[plugins.tess_net]`（`export = "static"`）声明依赖，`build.ps1` 在构建时：

1. 读取 `tess.net` `.tlb`（默认 `libs/tess.net.0.1.0.tlb`）；
2. 将其复制到临时暂存目录 `libs/`，并写入仅含 `[plugins.tess_net]` 的暂存清单；
3. 执行 `tessc build --plugin-mode=dynamic`，由 tessc 将 net 源码以 `export = "static"` 合并进 HTTP 插件（归档内 `src/deps/tess_net/`）；
4. 产出**自包含**的 `tess.http.<version>.tlb`——宿主只需声明 `tess_http`，无需再声明 `tess_net`。

net 的 win / posix `.tlb` 归档内统一含 `src/win.tess` 入口，HTTP 源码无需平台分支；构建脚本负责校验 net `.tlb` 的 target 与 `-Platform` 一致。

TLS 采用 OpenSSL 3 `extern` FFI，同样按平台切换后端源码：默认编译 `tls_win.tess`（Windows：`libssl-3-x64.dll`/`libcrypto-3-x64.dll` + `ws2_32`），POSIX 构建时 `build.ps1` 在暂存目录用 `tls_posix.tess`（`libssl.so.3`/`libcrypto.so.3` + libc）替换 `tls_win.tess`。

## 目录结构

```text
VERSION                       版本号（以 tess.toml 与 src/http/tess.http.tess 为准）
tess.toml                     仓库根 L2 插件清单（[package]/[lib]/[lib.exports]/[build]/[plugins.tess_http]/[plugins.tess_net]）
libs/tess.net.0.1.0.tlb       Tess.Net 插件库依赖（[plugins.tess_net] 静态合并来源）
build.ps1                     打包脚本：暂存源码与 net .tlb → tessc build 产出 dist/tess.http.<version>.tlb（逐步打印原始命令）
src/http/
  tess.http.tess              插件根模块与扁平导出层（[lib] root 与 .tlb 入口，含版本/平台字面量）
  http.tess                   纯协议层（URL/状态码/头部/请求响应构建解析/chunked/base64，无网络依赖）
  client.tess                 客户端（连接/发送/读取/单次请求/便捷函数，http 与 https）
  tls.tess                    TLS 流层（平台无关：握手/读写/关闭/句柄控制块）
  tls_common.tess             TLS 公共原生内存与错误辅助
  tls_win.tess                TLS Windows 后端（OpenSSL 3 DLL + ws2_32）
  tls_posix.tess              TLS POSIX 后端（libssl.so.3 + libc，POSIX 构建时替换 tls_win.tess）
  server.tess                 服务端辅助（监听/接受/读请求/写响应/关闭）
dist/
  tess.http.0.2.0.tlb         插件专用库（不纳入 Git）
tests/
  http_protocol_test.tess     纯协议层单元测试（tessc test，直接导入源码）
  http_plugin_smoke.tess      插件导出层冒烟校验程序（tessc run，离线）
  http_https_live.tess        HTTPS 联网实测（tessc run，需外网与 OpenSSL 3 运行时）
examples/
  tess.toml                   独立示例项目清单（[plugins.tess_http] 引用同目录 .tlb）
  build.ps1                   示例构建脚本
  src/main.tess               单入口示例宿主（url-encode / url-decode / parse-url / status / get / https-get / serve / demo）
  README.md                   示例运行说明
  libs/tess.http.0.2.0.tlb    插件专用库副本（build.ps1 -OutputDir examples/libs 产出）
```

## 构建 `.tlb`

Windows 宿主（win-x64）：

```powershell
powershell -File build.ps1
```

参数：

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `-SourceDir` | `src/http` | HTTP 插件源码目录 |
| `-OutputDir` | `dist` | 产物输出目录（相对仓库根） |
| `-Platform` | 宿主平台 | `win`（win-x64）或 `posix`（posix-x64）；需提供对应目标的 net `.tlb` |
| `-NetTlb` | `libs/tess.net.0.1.0.tlb` | 作为 `[plugins.tess_net]` 静态依赖的 `tess.net` `.tlb` 路径 |

POSIX 目标需先构建 posix 版 net `.tlb`，再通过 `-NetTlb` 指定给 HTTP 插件构建：

```powershell
pwsh -File ../net/deploy/build.ps1 -Platform posix -OutputDir dist
pwsh -File build.ps1 -Platform posix -NetTlb ../net/dist/tess.net.0.1.0.tlb
```

产物：`dist/tess.http.<version>.tlb`，归档内 `tlb.json` 的 `alias = "tess_http"`、`target` 与所选平台一致，`deps` 含静态合并的 `tess_net`。

## 宿主接入

宿主项目 `tess.toml`：

```toml
[package]
name = "my_app"
version = "0.1.0"

[build]
plugin-mode = "static"

[plugins.tess_http]
tlb = "tess.http.0.2.0.tlb"   # 相对清单目录，不得含 ..
```

宿主源码：

```tess
import plugin::tess_http;

fn main() -> Result<Unit, Error> {
    let url = "http://127.0.0.1:8080/hello";
    let headers = "";
    let response = tess_http::get(&url, &headers, 5000)?;
    let status = tess_http::response_status(&response)?;
    let body = tess_http::response_body(&response)?;
    print(format!("HTTP {}\n{}\n", status, body));
    return ok(());
}
```

> 宿主侧每次插件调用均返回 `Result<T, Error>`（ABI 状态码包装），可用 `?` 取值；`&T` 借用只能用于函数参数，字面量需先绑定到局部变量再取 `&`。

## 测试与示例

```bash
# 纯协议层单元测试（无需构建 tlb）
tessc test tests/http_protocol_test.tess

# 构建插件 tlb 后运行导出层冒烟校验（仓库根目录）
tessc run tests/http_plugin_smoke.tess

# 可选：HTTPS 联网实测（需外网与 OpenSSL 3 运行时库）
tessc run tests/http_https_live.tess

# 构建并运行示例
powershell -File build.ps1 -OutputDir examples/libs
powershell -File examples/build.ps1
examples\dist\tess_http_examples.exe demo
examples\dist\tess_http_examples.exe https-get https://example.com/ 15000
```

示例子命令：`url-encode <text>`、`url-decode <text>`、`parse-url <url>`、`status <code>`、`get <url> [timeout_ms]`、`https-get <url> [timeout_ms]`、`serve [port]`、`demo`。

> 工具链说明（tessc 0.6.14）：自举端「宿主消费带依赖的插件」依赖物化尚未实现，宿主清单需同时声明 `[plugins.tess_net]` 才能静态编译含 `import plugin::tess_net` 的插件源码。仓库根 `tess.toml` 已声明，因此 `tessc run tests/http_plugin_smoke.tess` 正常；`examples/tess.toml` 仅声明 `tess_http`，`examples/build.ps1` 的静态构建会报 `E9005 unknown plugin tess_net`，可改用动态模式验证示例（见 `examples/README.md`）。

## 插件导出 API（`plugin::tess_http`）

宿主侧所有函数调用均返回 `Result<T, Error>`（下文以插件实现签名列出返回值）。

### 元数据与错误判定

| 函数 | 返回 | 说明 |
| --- | --- | --- |
| `package_name()` / `package_version()` / `package_platform()` | `String` | 包名 `tess.http`、版本、目标平台（`win-x64`/`posix-x64`） |
| `default_timeout_ms()` / `max_response_size()` | `Int` | 默认超时 10000、响应缓冲上限 16777216 |
| `default_user_agent()` | `String` | `tess.http/0.2.0` |
| `is_error_kind(message, kind)` | `Bool` | 错误消息是否属于指定类别前缀 |
| `is_timeout` / `is_invalid_argument` / `is_protocol_error` / `is_unsupported_scheme` / `is_tls` / `is_closed` / `is_connection_refused` | `Bool` | 常用错误类别判定 |

### URL 与查询参数

| 函数 | 返回 | 说明 |
| --- | --- | --- |
| `url_encode(text)` | `String` | 百分比编码（保留 unreserved） |
| `url_decode(text)` | `Result<String, Error>` | 百分比解码（`%XX`） |
| `url_parse_scheme(url)` / `url_parse_host(url)` | `String` | 协议名（小写）/ 主机名（去 IPv6 方括号与 userinfo） |
| `url_parse_port(url)` | `Int` | 显式端口（无则 0） |
| `url_parse_path(url)` / `url_parse_query(url)` / `url_parse_fragment(url)` | `String` | 路径（默认 `/`）/ 查询串 / 片段 |
| `url_build(scheme, host, port, path)` | `String` | 组成 URL（默认端口省略，IPv6 自动加方括号） |
| `default_port(scheme)` | `Int` | http=80、https=443、其它 0 |
| `query_get(query, name)` | `String` | 读取查询参数（`+` 与 `%XX` 解码） |

### 状态码、方法与头部

| 函数 | 返回 | 说明 |
| --- | --- | --- |
| `status_text(code)` | `String` | 标准原因短语（未知为 `Unknown`） |
| `status_is_informational/success/redirect/client_error/server_error(code)` | `Bool` | 状态码类别判定 |
| `method_is_valid(method)` | `Bool` | HTTP token 校验 |
| `header_get(headers, name)` / `header_has(headers, name)` | `String` / `Bool` | 大小写不敏感读取/判断 |
| `header_set(headers, name, value)` | `String` | 同名替换或追加，返回规范 CRLF 头块 |
| `header_remove(headers, name)` | `String` | 删除指定头 |

### 请求/响应构建与解析

| 函数 | 返回 | 说明 |
| --- | --- | --- |
| `build_request(method, url, headers, body)` | `Result<String, Error>` | 构建 HTTP/1.1 请求（自动 Host / Content-Length / Connection: close） |
| `build_get(url, headers)` / `build_post(url, headers, body)` | `Result<String, Error>` | 便捷请求构建 |
| `build_response(status, reason, headers, body)` | `Result<String, Error>` | 构建响应（自动 Content-Length / Connection: close） |
| `build_text_response(status, body)` | `Result<String, Error>` | `text/plain; charset=utf-8` 响应 |
| `request_method/target/version/path/query(request)` | `String` | 请求行与目标解析 |
| `request_headers(request)` / `request_header(request, name)` | `String` | 请求头块 / 指定头 |
| `request_body(request)` | `Result<String, Error>` | 请求体（chunked 自动解码） |
| `response_status(response)` | `Result<Int, Error>` | 状态码（格式错误返回 `protocol error`） |
| `response_version/reason/headers(response)` | `String` | 版本 / 原因短语 / 头块 |
| `response_header(response, name)` | `String` | 指定响应头 |
| `response_body(response)` | `Result<String, Error>` | 响应体（chunked 自动解码；按 Content-Length 截取） |

### 传输编码与认证

| 函数 | 返回 | 说明 |
| --- | --- | --- |
| `decode_chunked(body)` | `Result<String, Error>` | 解码 chunked 消息体 |
| `encode_chunked(body)` | `String` | 单 chunk 编码 |
| `base64_encode(data)` | `String` | Base64 编码（`&[UInt8]` 入参） |
| `base64_decode(text)` / `base64_decode_text(text)` | `Result<String, Error>` | Base64 解码并按 UTF-8 转字符串 |
| `basic_auth_header(username, password)` | `String` | `Basic <base64(user:pass)>` |
| `string_to_bytes(text)` / `bytes_to_string(data)` | `[UInt8]` / `String` | UTF-8 字节转换 |

### 客户端

| 函数 | 返回 | 说明 |
| --- | --- | --- |
| `client_connect(host, port, timeout_ms)` | `Result<Int, Error>` | 连接（返回流句柄） |
| `client_send_request(stream, request, timeout_ms)` | `Result<Int, Error>` | 发送完整请求，返回发送字节数 |
| `client_read_response(stream, timeout_ms)` | `Result<String, Error>` | 读取完整响应文本（Content-Length / chunked / 关闭边界） |
| `client_close(stream)` | `Unit` | 关闭流 |
| `request(host, port, request, timeout_ms)` | `Result<String, Error>` | 连接→发送→读取→关闭，返回响应文本 |
| `request_url(method, url, headers, body, timeout_ms)` | `Result<String, Error>` | 解析 URL 并发送（`http` 明文 / `https` TLS，默认端口 80 / 443） |
| `get(url, headers, timeout_ms)` | `Result<String, Error>` | GET 请求 |
| `post/put/patch(url, headers, body, timeout_ms)` | `Result<String, Error>` | POST / PUT / PATCH 请求 |
| `delete/head(url, headers, timeout_ms)` | `Result<String, Error>` | DELETE / HEAD 请求 |

### TLS 客户端流（HTTPS）

| 函数 | 返回 | 说明 |
| --- | --- | --- |
| `tls_connect(host, port, timeout_ms)` | `Result<Int, Error>` | 建立 TCP + TLS 连接（严格校验证书链与主机名），返回 TLS 流句柄 |
| `tls_send(stream, data, timeout_ms)` | `Result<Int, Error>` | 发送完整文本（UTF-8），返回发送字节数 |
| `tls_read(stream, max_len, timeout_ms)` | `Result<String, Error>` | 读取最多 `max_len` 字节并按 UTF-8 解码（对端关闭返回空串） |
| `tls_close(stream)` | `Unit` | 关闭 TLS 流（幂等） |

### 服务端辅助

| 函数 | 返回 | 说明 |
| --- | --- | --- |
| `server_listen(host, port)` | `Result<Int, Error>` | 监听（返回监听器句柄） |
| `server_local_addr(listener)` | `Result<String, Error>` | 实际绑定地址 `ip:port` |
| `server_accept(listener, timeout_ms)` | `Result<Int, Error>` | 带超时接受连接（返回流句柄） |
| `server_read_request(stream, timeout_ms)` | `Result<String, Error>` | 读取完整请求（头 + 请求体） |
| `server_write_response(stream, response, timeout_ms)` | `Result<Unit, Error>` | 发送完整响应文本 |
| `server_respond(stream, status, headers, body, timeout_ms)` | `Result<Unit, Error>` | 构建并发送响应 |
| `server_respond_text(stream, status, body, timeout_ms)` | `Result<Unit, Error>` | 构建并发送文本响应 |
| `server_close_stream(stream)` / `server_close_listener(listener)` | `Unit` | 关闭流 / 监听器 |

## 平台说明

- Windows 后端已在 Windows 11 x64（tessc 0.6.14）完成构建、协议单测、插件冒烟与示例端到端验证。
- POSIX 目标可复用同一份 HTTP 源码，仅需提供 posix 版 `tess.net` `.tlb`；当前仓库未在 Linux 宿主实机运行验证。
