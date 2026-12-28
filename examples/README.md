# Tess.Http 示例项目

基于 Tess.Http L2 插件（`plugin::tess_http`）的独立示例项目，拥有独立的 `tess.toml` 清单与单入口源码 `src/main.tess`（子命令切换案例）：

| 子命令 | 说明 |
| --- | --- |
| `url-encode <text>` | URL 百分比编码 |
| `url-decode <text>` | URL 百分比解码 |
| `parse-url <url>` | 解析并打印 URL 各组成部分 |
| `status <code>` | 打印状态码原因短语与类别 |
| `get <url> [timeout_ms]` | 发送 HTTP(S) GET 请求并打印状态与响应体（支持 http 明文与 https TLS） |
| `https-get <url> [timeout_ms]` | `get` 的 HTTPS 别名（演示 HTTPS 请求） |
| `serve [port]` | 启动最小 HTTP 回显服务（默认端口 8080，接受超时继续监听） |
| `demo` | 单进程回环演示（构建请求 → 发送 → 服务端读取/响应 → 客户端解析响应） |

## 项目结构

```text
examples/
  tess.toml           独立项目清单（[package]/[build]/[plugins.tess_http]）
  build.ps1           构建脚本：校验清单引用的 .tlb 后编译为独立可执行文件
  src/main.tess       单入口示例宿主（子命令切换）
  README.md           本说明
  libs/tess.http.0.2.0.tlb 插件专用库（按宿主平台构建；不纳入 Git，需先生成）
  dist/               构建产物目录（不纳入 Git）
```

## 准备 `.tlb`

`tess.toml` 中 `[plugins.tess_http]` 引用 `libs/tess.http.0.2.0.tlb`（tessc 要求 `tlb` 路径相对清单目录且不得含 `..`）。
在仓库根目录执行打包脚本，将产物输出到 `examples/libs/`：

```powershell
# Windows 宿主（win-x64 后端，默认读取 libs/tess.net.0.1.0.tlb）
powershell -File build.ps1 -OutputDir examples/libs

# POSIX 宿主（需先构建 posix 版 net tlb 并通过 -NetTlb 传入）
pwsh -File build.ps1 -Platform posix -NetTlb ../net/dist/tess.net.0.1.0.tlb -OutputDir examples/libs
```

> 也可以直接把仓库根目录 `dist/tess.http.0.2.0.tlb` 复制到 `examples/libs/`（须与宿主平台一致）。

## 构建可执行文件

```powershell
# 默认输出到 examples/dist/tess_http_examples.exe（非 Windows 宿主无 .exe 后缀）
powershell -File examples/build.ps1

# 自定义输出目录（相对 examples/ 或绝对路径）
powershell -File examples/build.ps1 -OutputDir dist
```

失败即报错：`tessc` 缺失、清单/源码/`.tlb` 缺失、构建非零退出或未产出可执行文件均直接退出。

> 工具链说明（tessc 0.6.14）：自举端「宿主消费带依赖的插件」依赖物化尚未实现。`tess.toml` 仅声明 `tess_http` 时，静态构建会在插件源码的 `import plugin::tess_net` 处报 `E9005 unknown plugin tess_net`。可临时改用动态模式构建并运行：
> ```powershell
> cd examples
> tessc build --plugin-mode=dynamic -o dist/tess_http_examples.exe src/main.tess
> ./dist/tess_http_examples.exe demo
> ```

## 运行示例

在 `examples` 目录下执行（`tessc` 自动读取同目录 `tess.toml`）：

```bash
tessc run src/main.tess -- url-encode "a b/c"
tessc run src/main.tess -- url-decode "a%20b%2Fc"
tessc run src/main.tess -- parse-url "http://example.com:8080/a?x=1#f"
tessc run src/main.tess -- status 404
tessc run src/main.tess -- demo

# 终端 1：启动回显服务
tessc run src/main.tess -- serve 8080
# 终端 2：发送 GET 请求
tessc run src/main.tess -- get http://127.0.0.1:8080/hello 5000

# HTTPS 联网请求（需外网与 OpenSSL 3 运行时库，见仓库 README）
tessc run src/main.tess -- https-get https://example.com/ 15000
```

`demo` 预期输出（端口为随机分配）：

```text
demo listener: 127.0.0.1:xxxxx
request:
POST /hello?name=tess HTTP/1.1
Content-Type: text/plain
Host: 127.0.0.1:xxxxx
Content-Length: 9
Connection: close

demo body
sent 130 bytes
server got: POST /hello ? name=tess body='demo body'
client got: HTTP 200 OK
client body: hello from tess.http
demo: ok
```

## 静态检查与格式化

```bash
# 在 examples 目录下
tessc fmt --check src/main.tess
tessc check src/main.tess
```
