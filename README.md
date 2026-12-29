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

## 版本（0.2.2）

- 版本号升级至 `0.2.2`：`package_version` / `default_user_agent`（`tess.http/0.2.2`）、`VERSION`、`tess.toml`、示例清单与冒烟测试断言同步更新。
- 根 `tess.toml` 改用 `plugins_dir = "~/.tailor/plugins/"` 解析 `tess_net` 依赖（`tess.net/0.1.4/tess.net.0.1.4.tlb`），仓库内不再跟踪 `libs/tess.net.0.1.4.tlb`；示例产物更新为 `examples/libs/tess.http.0.2.2.tlb`。

## 修复（0.2.1）

- 背景：报告 `tailor/doc/报告/20261229/tailor-search超时与静默无输出根因分析报告.md` 定位到两处缺陷：
  1. **TLS FFI 32 位返回值零扩展导致崩溃**：OpenSSL `SSL_read`/`SSL_write` 失败返回 `-1`；Tess `extern` 仅支持 64 位 `Int` 返回，Windows x64 下 32 位返回值只保证 EAX（高 32 位清零），`rc` 变成 `0x00000000FFFFFFFF`（4294967295）。`tls.tess::impl_read` 的 `rc > 0` 误判为成功读取并调用 `buffer_to_bytes(buf, rc)` 越界读取 8192 字节缓冲区，触发访问违例（退出码 139 / `0xC0000005`，静默无输出）；`SSL_write` 失败亦被当成成功写入。
  2. **Windows 非阻塞 connect 错误分类缺陷**：`tls_win.tess` 的 connect 等待只监听 `writefds`，Windows 下连接被拒只在 `exceptfds` 就绪，导致拒绝连接拖满超时并统一误报 `timeout: connect timed out`；多地址未共享总超时预算。
- 修复内容：
  - `tls_common.tess` 新增 `sign_extend_i32(value)` 与 `io_bounds_message(context, returned, limit)`；`tls_win.tess` / `tls_posix.tess` 对所有返回 C `int` 的 extern 调用（`SSL_*`、`SSL_CTX_*`、`X509_VERIFY_PARAM_set1_ip_asc`、`connect`、`select`/`poll`、`getsockopt`/`setsockopt`、`ioctlsocket`/`ioctl`、`getaddrinfo`、`WSAStartup`/`WSAGetLastError`、`clock_gettime` 等）统一做 32 位符号扩展（Windows `socket` 返回 64 位 `SOCKET`，不做扩展）；
  - `tls.tess::impl_read` 增加 `rc <= max_len` 上限校验、`impl_write_all` 增加 `rc <= total - offset` 上限校验，异常返回值返回 `tls: read failed` / `tls: write failed` 而非越界访问；
  - `tls_win.tess` 新增 `select_connect_wait`（同时监听 `writefds` 与 `exceptfds`），就绪后读取 `SO_ERROR` 返回真实错误类别（`connection refused:` / `network unreachable:` 等）；`tls_win.tess` / `tls_posix.tess` 的 `tcp_connect` 对多地址共享总超时预算；
  - 静态合并的 `tess_net` 依赖升级 0.1.3 → 0.1.4（`libs/tess.net.0.1.4.tlb`）：net 0.1.4 对 `send`/`recv`/`sendto`/`select` 等返回值做符号扩展与上下界校验、Windows connect 等待监听 `exceptfds`、`tcp_connect_timeout` 共享总超时预算。
- 验证：本地自签证书 HTTPS 服务正常响应返回 `HTTP 200 OK`；完成握手后服务端沉默（读超时）返回 `error: timeout: tls read timed out`、退出码 1，不再崩溃/无输出。`tests/tls_common_test.tess` 覆盖 `sign_extend_i32` 边界值；`tests/http_plugin_smoke.tess` 校验 HTTPS 连接失败错误类别。

## 内存与释放优化（0.1.4）

- 报告 `tailor-server/output/memory/memory-leak-report-root-path-0.1.3.md` 指出：Tess 无 GC、ARC 未释放的内存在进程存活期间单调增长；每次请求固定残留主要来自宿主↔插件导出边界（每请求 8 次调用）、插件内 `build_response`/`compose_response` 的中间 String 拼接、`request_method`/`request_path` 重复复制，以及 `tess_net` 流句柄控制块 40 B/连接未释放。本插件 0.1.4 完成插件侧可处理部分：
  - **依赖升级**：静态合并的 `tess_net` 依赖 0.1.2 → 0.1.3（`libs/tess.net.0.1.3.tlb`）。net 0.1.3 在 `stream_close` / `listener_close` / `udp_close` 关闭底层套接字后 `free_mem` 句柄控制块，消除 40 B/连接原生堆泄漏；**关闭后的句柄立即失效，不可再读取/重复关闭**（宿主 close 后不得再访问句柄）。
  - **响应/请求低分配重构**：`header_get_value` / `header_has_value` / `header_value_contains_ci` / `header_set_value` / `header_remove_value` / `content_length_of` / `body_offset_of` 等内部 helper 改收 `&String` 借用，公共导出与内部调用不再叠加 `.to_string()` 副本；`build_request` / `build_response` 直接借用传入的 `headers`/`body`，去掉入口处 `base_headers`/`payload` 整串副本；`build_text_response` 传空 reason，由 `compose_response` 统一取标准短语。经探针实测，把 `compose_response`/`compose_request` 的头块/正文副本提升为多个局部 String 或改为单次 `format(...)` 总装反而增加插件镜像同时保留的局部 String（`server_respond` 残留约 +110 B），故保持逐段重赋值拼接、只削减入口副本。
  - **请求行单次扫描**：`request_method` / `request_target` / `request_version` / `request_path` / `request_query` 复用单次首行 token 扫描 helper（一次复制完成首行定位、首尾 trim 与按空格分词），去掉原 `request_space_part` → `first_line_span` → `span_trimmed` → `space_token_span` 的多层复制链；语义保持不变。
  - **零 String 请求行解析导出（新增 1 个导出，共 88 个）**：
    - `request_line_into(request, dst, dst_cap) -> Result<Int, Error>`：一次插件调用解析请求行并写入调用方原生缓冲，输出 `method + "\n" + path`（`path` 语义同 `request_path`：`?` 之前部分，目标以 `?` 开头时为 `/`，缺失时为空串），返回写入字节数；全程不构造结果 String。`dst == 0` → `invalid argument: dst must not be zero`；`dst_cap <= 0` → `invalid argument: dst_cap must be positive`；容量不足 → `invalid argument: dst_cap is too small for request line` 且不写入任何字节。
  - **读响应/请求头部边界扫描**：`server.tess` / `client.tess` 的 `header_end_of_text` 合并为一次复制同时判定 CRLFCRLF 与 LFLF，去掉两次 `to_string()` 复制。
- 宿主侧接入建议（报告 §5.1，属宿主仓库改造，本插件不强制）：
  - 原生缓冲（`buffer_alloc`）在服务启动时一次性分配并复用，退出/失败路径再 `buffer_free`，减少每请求 alloc/free 两次导出调用；
  - 请求行解析改用 `request_line_into` 一次导出替代 `request_method` + `request_path` 两次导出（少一次跨插件调用），并可按需复用小型原生缓冲；
  - 宿主侧拼好完整响应文本（宿主 `format`/拼串经 0.6.18 实测无残留）后调用 `server_write_response`，可绕开插件内 `server_respond` 的响应 String 构造；`handle_request_with_meta` 等宿主函数改为单出口或 `&String` 借用可去掉按值新鲜请求串的线性残留（约 1.14 B/请求字节）。
- 既有导出签名与返回语义保持不变；建议宿主使用 tessc 0.6.18+ 构建（本仓库在 tessc 0.6.20.0 完成构建与冒烟验证）。

## HTTPS / TLS（0.2.0）

- 在 0.1.4 内存优化基础上合入 HTTPS 客户端支持：`client.tess` 的 `request_url` 与便捷动词（`get`/`post`/`put`/`patch`/`delete`/`head`）按 URL 协议选择明文 TCP 或 TLS（默认端口 80 / 443），其它协议返回 `unsupported scheme`。
- 新增 TLS 平台模块：`tls.tess`（平台无关 TLS 流层：握手/读写/关闭/句柄控制块）、`tls_common.tess`（原生内存与错误辅助）、`tls_win.tess`（Windows：OpenSSL 3 `libssl-3-x64.dll`/`libcrypto-3-x64.dll` + `ws2_32`）、`tls_posix.tess`（POSIX：`libssl.so.3`/`libcrypto.so.3` + libc；POSIX 构建时在暂存目录替换 `tls_win.tess`）。
- 证书校验始终严格（默认/系统 CA + `SSL_VERIFY_PEER` + 主机名 / IP 校验），失败返回 `tls:` 前缀错误并提供 `is_tls` 判定导出。
- 新增低层 TLS 流导出：`tls_connect` / `tls_send` / `tls_read` / `tls_close`；总导出数 93。

## 内存与释放优化（0.1.3）

- 报告 `tailor-server/output/memory/memory-leak-report-root-path-0.1.2-recheck.md` 复测指出：0.1.2 插件镜像内的 String 分配未可靠回收（跨插件返回/内部切片/拼接约 1×长度残留），叠加 net 文本解码逐字符拼接与 HTTP 读路径整包重赋值、头块切片、提前 return。本插件 0.1.3 依赖 Tess.Net 0.1.2（`libs/tess.net.0.1.2.tlb`，含 `buffer_to_string` 分组化、`plugin_read_text` 单出口与零 String 文本读导出），并完成插件侧继续优化：
  - **读循环单出口**：`server_read_request` / `client_read_response` 改为状态变量单出口循环，首块直接赋值（取消 `"" + chunk` 复制），消除提前 return 对 String 释放的干扰；
  - **头部范围扫描**：新增 `http::header_get_in_range` / `http::content_length_in_range` / `http::is_chunked_headers_in_range`，读循环与 `request_body`/`response_body` 直接在报文文本范围内解析头字段，不再切片整块头文本 `head_text`；`header_block_of` 改为偏移单次 `byte_slice`；
  - **零 String 原生缓冲读导出（新增 4 个导出，共 87 个）**：
    - `buffer_alloc(size) -> Int` / `buffer_free(ptr) -> Unit`：分配/释放调用方原生缓冲（经 `tess_net::buffer_alloc` / `buffer_free`，`size <= 0` 或失败返回 0）；
    - `server_read_request_into(stream, timeout_ms, dst, dst_cap) -> Result<Int, Error>`：用 `tess_net::stream_read_text_into` 将解码后的请求文本直接写入调用方原生缓冲并返回字节数，头部边界 / Content-Length / chunked 完整性用 unsafe `load_u8` 直接扫描（`http::native_header_end` / `native_content_length` / `native_is_chunked` / `native_chunked_complete`），全程不构造 String；
    - `client_read_response_into(stream, timeout_ms, dst, dst_cap) -> Result<Int, Error>`：客户端响应零 String 读入调用方原生缓冲；
  - **依赖与工具链**：静态合并的 `tess_net` 依赖 0.1.1 → 0.1.2；建议宿主使用 tessc 0.6.18+ 构建（含 String 返回所有权归一与提前 return 重赋值释放修复）。
- 零 String 读导出约定：`dst` 为可写原生缓冲地址，`dst_cap` 为其容量（字节）；单次读取最多 8192 字节并按 UTF-8 有损解码（非法字节替换为 U+FFFD，最坏三倍扩张，建议预留至少 24576 字节余量）。容量不足返回 `invalid argument: dst_cap ...` 错误而非部分结果；对端关闭/读错误前已有数据时返回已写入字节数（客户端对端直接关闭返回 0）。宿主可自行把原生缓冲字节解码为 String（宿主侧 MIR 会回收临时 String）：

```tess
let cap = 8192 * 3;
let buf = tess_http::buffer_alloc(cap)?;
let n = tess_http::server_read_request_into(stream, 30000, buf, cap)?;
// 宿主读取 buf 的 n 个字节拼装 String（如 unsafe { load_u8(buf + i) } + format 分块）
match (tess_http::buffer_free(buf)) {
    case ok(_) => {}
    case err(_) => {}
}
```

- 既有导出签名与返回语义保持不变；`request_body` / `response_body` 对 chunked 与 Content-Length 的处理语义不变。

## 内存与释放优化（0.1.2）

- 报告 `tailor-server/output/memory/memory-leak-report-root-path.md` 指出：插件内把接收字节逐字节 `push` 进 `[UInt8]` 会按数组容量 2 的幂翻档遗留旧缓冲（512/1024/2048/4096 档单次跳增 12~51 KB）；同时导出层每次调用的参数复制与固定桥接残留也会放大泄漏。本插件 0.1.2 依赖 Tess.Net 0.1.1（`libs/tess.net.0.1.1.tlb`）完成插件侧释放优化：
  - **读路径文本直通**：`server_read_request` 与客户端读响应改用 `tess_net::stream_read_text_timeout`（net 侧原生缓冲 `read_into` 接收 + 直接 UTF-8 解码），HTTP 插件内以 String 累积并按字节下标扫描请求/响应头与 chunked 完整性（新增 `http::chunked_text_complete`），不再经 `payload_bytes` → `for push` → `buf.slice` → `bytes_to_string` 的逐字节数组扩容链；
  - **写路径文本直通**：发请求/写响应改用 `tess_net::stream_write_all_text`（字符串直接写入原生缓冲发送），不再在插件内做 `string_to_bytes` 逐字节 `push`；
  - **导出层借用下传**：`tess.http.tess` 导出函数直接借用 `&String` / `&[UInt8]` 参数下传，移除 `plugin_copy_text` / `plugin_copy_bytes` 逐调用复制；`is_error_kind` 判定改为字节前缀比较，不再分配前缀字符串；
  - **依赖升级**：静态合并的 `tess_net` 依赖从 0.1.0 升级到 0.1.1（`stream_read_into`/`buffer_to_string`/`write_text` 原生路径、借用参数、幂等释放）。
- 行为说明：`stream_write_all_text` 无超时参数，写请求/写响应不再校验 `timeout_ms`（导出签名保留该参数以兼容调用方）；读暂存路径的 `stream_read_text_timeout` 仍按 `timeout_ms` 等待可读。读取按每次最多 8192 字节分块解码 UTF-8，若多字节字符恰好跨越读取边界会被替换为 U+FFFD（导出层返回 String 本身即为有损 UTF-8 解码，影响仅限于超大非 ASCII 报文）。
- 公开导出 API 签名与返回语义保持不变；建议宿主使用 tessc 0.6.16+ 构建。

## 内存与字符串构建（0.1.1）

- 报告 `tailor-server/output/memory-leak-report.md` 指出 tessc 0.6.15 下字符串 `+` / `format(...)` 的中间 String 不回收且呈 O(n²) 增长。tessc 0.6.16 已修复表达式临时值与重赋值中间 String 的回收，但 `trim()` / `to_lower()` / `split()` 等运行时返回值、`[String]` 数组元素以及含提前返回函数内的 String 重赋值仍会保留；本插件 0.1.1 完成插件侧低分配改造：
  - `bytes_to_string` 改为 32 码点分块聚合后再拼入结果串，不再逐字符整串拼接；
  - 头部读写、请求/响应解析与 URL/查询参数解析改为基于字节下标的范围扫描（`Span`），不再分配 `trim`/`to_lower`/`split` 中间字符串与 `[String]` 数组；
  - `build_request` / `build_response` 校验与报文组装分离，组装函数无提前返回并使用逐段重赋值，确保编译器插入旧值回收；
  - `url_encode`、`base64_encode`、`chunk_hex` 使用 `[UInt8]` 缓冲累积后一次性转回 String；`decode_chunked` 与 `client/server` chunked 完整性判定直接做字节线性扫描；
  - `is_error_kind` 等错误判定不再拼接 `kind + ": "`。
- 公开导出 API 与返回语义保持不变；建议宿主使用 tessc 0.6.16+ 构建以同时获得运行时中间 String 回收修复。

## 与 Tess.Net 的关系

`client.tess` / `server.tess` 通过 `import plugin::tess_net;` 依赖 Tess.Net 插件，根 `tess.toml` 以 `[plugins.tess_net]`（`export = "static"`）声明依赖，`build.ps1` 在构建时：

1. 读取 `tess.net` `.tlb`（默认 `libs/tess.net.0.1.4.tlb`）；
2. 将其复制到临时暂存目录 `libs/`，并写入仅含 `[plugins.tess_net]` 的暂存清单；
3. 执行 `tessc build --plugin-mode=dynamic`，由 tessc 将 net 源码以 `export = "static"` 合并进 HTTP 插件（归档内 `src/deps/tess_net/`）；
4. 产出**自包含**的 `tess.http.<version>.tlb`——宿主只需声明 `tess_http`，无需再声明 `tess_net`。

net 的 win / posix `.tlb` 归档内统一含 `src/win.tess` 入口，HTTP 源码无需平台分支；构建脚本负责校验 net `.tlb` 的 target 与 `-Platform` 一致。

TLS 采用 OpenSSL 3 `extern` FFI，同样按平台切换后端源码：默认编译 `tls_win.tess`（Windows：`libssl-3-x64.dll`/`libcrypto-3-x64.dll` + `ws2_32`），POSIX 构建时 `build.ps1` 在暂存目录用 `tls_posix.tess`（`libssl.so.3`/`libcrypto.so.3` + libc）替换 `tls_win.tess`。

## 目录结构

```text
VERSION                       版本号（以 tess.toml 与 src/http/tess.http.tess 为准）
tess.toml                     仓库根 L2 插件清单（[package]/[lib]/[lib.exports]/[build]/[plugins.tess_http]/[plugins.tess_net]）
libs/tess.net.0.1.4.tlb       Tess.Net 插件库依赖（[plugins.tess_net] 静态合并来源）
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
  tess.http.0.2.2.tlb         插件专用库（不纳入 Git）
tests/
  http_protocol_test.tess     纯协议层单元测试（tessc test，直接导入源码）
  tls_common_test.tess        TLS 公共辅助纯函数测试（tessc test：sign_extend_i32 / io_bounds_message）
  http_plugin_smoke.tess      插件导出层冒烟校验程序（tessc run，离线）
  http_https_live.tess        HTTPS 联网实测（tessc run，需外网与 OpenSSL 3 运行时）
examples/
  tess.toml                   独立示例项目清单（[plugins.tess_http] 引用 libs/ 下 .tlb）
  build.ps1                   示例构建脚本
  src/main.tess               单入口示例宿主（url-encode / url-decode / parse-url / status / get / https-get / serve / demo）
  README.md                   示例运行说明
  libs/tess.http.0.2.2.tlb    插件专用库副本（build.ps1 -OutputDir examples/libs 产出，随仓库跟踪）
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
| `-NetTlb` | `libs/tess.net.0.1.4.tlb` | 作为 `[plugins.tess_net]` 静态依赖的 `tess.net` `.tlb` 路径 |

POSIX 目标需先构建 posix 版 net `.tlb`，再通过 `-NetTlb` 指定给 HTTP 插件构建：

```powershell
pwsh -File ../net/deploy/build.ps1 -Platform posix -OutputDir dist
pwsh -File build.ps1 -Platform posix -NetTlb ../net/dist/tess.net.0.1.4.tlb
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
tlb = "tess.http.0.2.2.tlb"   # 相对清单目录，不得含 ..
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

# TLS 公共辅助纯函数测试（无需构建 tlb）
tessc test tests/tls_common_test.tess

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

> 工具链说明（tessc 0.6.18）：宿主消费带依赖插件的依赖物化已可用；`examples/tess.toml` 仅声明 `tess_http` 时，`examples/build.ps1` 的静态构建已验证可直接成功（自动打包 `tess_http` 与 `tess_net`）。

## 插件导出 API（`plugin::tess_http`）

宿主侧所有函数调用均返回 `Result<T, Error>`（下文以插件实现签名列出返回值）。

### 元数据与错误判定

| 函数 | 返回 | 说明 |
| --- | --- | --- |
| `package_name()` / `package_version()` / `package_platform()` | `String` | 包名 `tess.http`、版本、目标平台（`win-x64`/`posix-x64`） |
| `default_timeout_ms()` / `max_response_size()` | `Int` | 默认超时 10000、响应缓冲上限 16777216 |
| `default_user_agent()` | `String` | `tess.http/0.2.2` |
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
| `request_line_into(request, dst, dst_cap)` | `Result<Int, Error>` | 一次调用解析请求行写入调用方原生缓冲：`method + "\n" + path`，返回字节数（零 String 路径，见「内存与释放优化（0.1.4）」） |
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
| `client_read_response_into(stream, timeout_ms, dst, dst_cap)` | `Result<Int, Error>` | 零 String 原生缓冲版响应读取（见「内存与释放优化（0.1.3）」） |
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
| `buffer_alloc(size)` / `buffer_free(ptr)` | `Int` / `Unit` | 分配 / 释放调用方原生缓冲（零 String 读导出配套） |
| `server_read_request_into(stream, timeout_ms, dst, dst_cap)` | `Result<Int, Error>` | 读取完整请求写入调用方原生缓冲（零 String 路径），返回字节数 |
| `client_read_response_into(stream, timeout_ms, dst, dst_cap)` | `Result<Int, Error>` | 读取完整响应写入调用方原生缓冲（零 String 路径），返回字节数 |

## 平台说明

- Windows 后端已在 Windows 11 x64（tessc 0.6.18）完成构建、协议单测、插件冒烟与示例端到端验证。
- POSIX 目标可复用同一份 HTTP 源码，仅需提供 posix 版 `tess.net` `.tlb`；当前仓库未在 Linux 宿主实机运行验证。
