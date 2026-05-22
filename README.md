# Codex Mobile Web

Codex Mobile Web 是一个本地 Web 客户端，用于在手机或同一网络中的其他浏览器上阅读和控制 Codex 会话。它连接 `codex app-server`，读取本地 Codex 状态，并提供紧凑的移动端界面，支持发送消息、上传图片/文件、只读显示模型和推理强度、显示额度、展示 live operation 卡片以及显示 turn 计时。

本仓库不包含 Codex 凭据、上传文件或内置 Codex 二进制文件。这些内容都是每台机器上的本地运行态数据。

## 平台状态

| 平台 | 单独运行 Mobile Web | 通过 mux 与 Desktop live 同步 | 说明 |
| --- | --- | --- | --- |
| Windows | 支持 | 通过随附 PowerShell launcher 支持 | 这是主要测试平台。 |
| macOS | 安装 `codex` CLI 后支持单独运行 Mobile Web | 已包含 launcher 脚本，但仍需要真实 Mac 验证 | macOS Desktop bridge 依赖 Codex Desktop 通过 `CODEX_CLI_PATH` 接受 shell wrapper。 |

单独运行 Mobile Web 指浏览器连接到这个本地服务器，由服务器启动或连接到 Codex app-server。Desktop live 同步指 Codex Desktop 和 Mobile Web 连接到同一个 mux 托管的 app-server，因此两个 UI 能看到同一个活动 turn 流。

## 运行要求

- Node.js `>= 22`
- Git
- 同一台机器上已安装并登录 Codex CLI
- 本地 Codex 状态目录，通常为：
  - Windows: `%USERPROFILE%\.codex`
  - macOS: `$HOME/.codex`
- 从另一台设备访问时，手机/浏览器需要位于同一 LAN、VPN 或 Tailscale 路由内

检查运行环境：

```bash
node --version
codex --version
```

如果 Codex CLI 尚未登录，请先使用该机器上的常规 Codex CLI/Desktop 流程完成登录。

## 克隆与验证

```bash
git clone https://github.com/pentiumxp/codex-mobile-web-public.git
cd codex-mobile-web-public
npm ci
npm run check
```

`npm ci` 会安装可选 Web Push 支持所需的一小组运行依赖。`npm run check` 会对 JavaScript 文件做语法检查。在 macOS 上还应运行：

```bash
npm run check:macos
```

## Windows 单独启动

在 PowerShell 中执行：

```powershell
cd C:\path\to\codex-mobile-web
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start-codex-mobile-web.ps1 -HostAddress 0.0.0.0 -Port 8787
```

在 Windows 本机打开：

```text
http://127.0.0.1:8787
```

在同一网络中的手机上打开：

```text
http://<windows-lan-ip>:8787
```

示例：

```text
http://192.168.1.25:8787
http://100.x.y.z:8787
```

启动脚本会优先使用这个本地 runtime 二进制文件：

```text
<repo>\.runtime\codex.exe
```

如果该文件不存在，则回退使用 `PATH` 中的 `codex`。

## Windows 后台启动

如果希望 Windows 用户登录后自动启动 Codex Mobile Web 且不显示控制台窗口，请安装随附的计划任务：

```powershell
cd C:\path\to\codex-mobile-web
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\install-codex-mobile-web-startup.ps1 -RunNow
```

这是默认模式。安装脚本会在当前 Windows 用户下注册名为 `Codex Mobile Web` 的任务，并使用 `AtLogOn` 触发器。该任务运行 `wscript.exe start-codex-mobile-web-hidden.vbs`，后者再以 `-WindowStyle Hidden` 启动 PowerShell，因此不会创建可见控制台窗口。

任务会在该用户登录后启动，并在该用户注销时停止。Windows 会话锁屏不影响运行。由于任务以该用户身份运行，Codex 工具调用会使用同一个用户配置文件，并可访问该用户的 WSL 发行版。

如果安装器由其他账号或 SYSTEM/提权自动化上下文启动，请显式传入目标身份和用户配置目录：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\install-codex-mobile-web-startup.ps1 -UserId "$env:COMPUTERNAME\$env:USERNAME" -UserProfilePath "$env:USERPROFILE" -RunNow
```

`-InteractiveLogon` 仍兼容旧安装命令，但现在用户登录启动已经是默认行为，因此不再需要该参数。

如果确实需要在任何用户登录前启动，或需要在用户注销后继续运行，可以在提权 PowerShell 会话中安装可选的 `LocalSystem` 任务：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\install-codex-mobile-web-startup.ps1 -RunAsSystem -RunNow
```

`LocalSystem` 不会保存 Windows 密码，也会使用隐藏 launcher，但它无法启动 WSL 发行版。如果 Codex 工具调用需要访问 WSL，请使用默认的用户登录模式。

### 手动重启 Mobile Web 共享链路

每日 `Codex Mobile Web Shared Chain Restart` 计划任务不再默认安装。同样范围的重启现在作为手机侧边栏中的手动控制提供：侧边栏 header 会在版本/更新 pill 旁显示一个小的 `Restart` 按钮，点击后会先确认再重启。

手动重启会调用已认证的 `POST /api/restart/shared-chain` 接口。该接口会在 HTTP 响应发出后启动 `restart-codex-mobile-shared-chain.ps1`，因此页面能在当前 Node listener 退出前显示确认结果。脚本只停止 Codex Mobile Web shared chain：`Codex Mobile Web` 启动任务、本工作区的隐藏/windowless launcher、本工作区的 `server.js`、本工作区的 mux 进程，以及 `<repo>\.runtime\codex.exe app-server`。随后它会删除过期的 mux endpoint 文件，重新启动 `Codex Mobile Web`，并等待 HTTP 与 mux 均就绪。

这个手动重启有意不重启 WSL、Codex Desktop 或其他无关本地服务。日志写入 `<repo>\.runtime\shared-chain-restart.log`。

任务仍会把安装用户的配置目录传入 launcher，因此继续使用正常 Codex 数据路径：

```text
USERPROFILE=<your Windows user profile>
CODEX_HOME=<your Windows user profile>\.codex
CODEX_MOBILE_RUNTIME_DIR=<repo>\.runtime
```

`CODEX_MOBILE_RUNTIME_DIR` 默认是 `<repo>\.runtime`。只有在明确希望运行态数据放到其他位置时才覆盖它。

任务会通过 `wscript.exe` 运行 `start-codex-mobile-web-hidden.vbs`，后者再以 `Hidden` 窗口样式启动 PowerShell 并等待它结束。PowerShell wrapper 在需要 shared-stream 模式时会先启动独立 mux endpoint，然后启动 Mobile Web。

```text
wscript.exe start-codex-mobile-web-hidden.vbs
```

默认情况下，启动任务会传入 `-EnsureStandaloneMux -RequireSharedAppServer`，因此 Mobile Web 会连接到单一 mux 托管的 app-server endpoint，而不是静默创建独立的托管 app-server 流。之后通过 `start-codex-desktop-shared.ps1` 启动 Codex Desktop 时，也可以连接到这个已有 mux endpoint。

如果你明确希望允许没有必需 mux endpoint 的 standalone fallback 行为，请用以下方式安装：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\install-codex-mobile-web-startup.ps1 -AllowManagedFallback -RunNow
```

windowless launcher 会把运行日志追加到：

```text
<repo>\.runtime\codex-mobile-web.startup.log
```

移除 Windows 登录启动任务：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\uninstall-codex-mobile-web-startup.ps1
```

## macOS 单独启动

在 macOS 上建议使用随附 launcher，这样服务器启动前会先把 `codex` 和 `node` 命令解析为真实可执行路径：

```bash
cd /path/to/codex-mobile-web
npm run check
npm run check:macos

./start-codex-mobile-web-macos.sh --host 0.0.0.0 --port 8787
```

launcher 默认值：

- `CODEX_HOME="$HOME/.codex"`
- `CODEX_MOBILE_HOST="0.0.0.0"`
- `CODEX_MOBILE_PORT="8787"`
- `CODEX_MOBILE_CODEX_EXE="$(command -v codex)"`
- `node` 来自 `command -v node`

如果只需要 Mac 本机访问，请绑定 loopback：

```bash
./start-codex-mobile-web-macos.sh --host 127.0.0.1 --port 8787
```

如果 `8787` 已被占用，请选择其他端口：

```bash
./start-codex-mobile-web-macos.sh --host 0.0.0.0 --port 8789
```

在 Mac 本机打开：

```text
http://127.0.0.1:8787
```

在同一网络中的手机上打开：

```text
http://<mac-lan-ip>:8787
```

用以下命令查看 Mac LAN IP：

```bash
ipconfig getifaddr en0
```

如果没有输出，请检查 Wi-Fi/Ethernet 网络接口：

```bash
ifconfig
```

macOS 可能会询问是否允许 Node.js 接受传入网络连接。如果需要手机通过 LAN 访问，请允许。如果只在 Mac 本机使用 `http://127.0.0.1:8787`，则不需要 LAN 防火墙访问权限。

## 认证

默认情况下，服务器需要 access key。

key 来源优先级：

1. `CODEX_MOBILE_KEY`
2. `CODEX_MOBILE_KEY_FILE`
3. 默认 runtime key 文件：
   - Windows/macOS: `<repo>/.runtime/access_key`

如果没有设置 `CODEX_MOBILE_KEY`，且 key 文件也不存在，服务器会在首次启动时创建一个持久随机 key。实现方式是生成 18 个随机字节并编码为 `base64url`，然后在操作系统支持的情况下用受限文件权限写入 key 文件。

典型生成 key 形态：

```text
H5X8q6z7Kp1xkY4nQm2AbcDe
```

key 按机器独立生成。不要复用他人的 key，也不要把它提交到 Git。

### 最简单登录流程

1. 启动服务器。
2. 在运行服务器的电脑上打开本地连接页：

```text
http://127.0.0.1:8787/connect
```

3. 用手机扫描二维码。二维码会打开 `http://<computer-ip>:8787/#key=...`，因此手机无需手动输入 access key 即可自动登录。
4. 登录成功后，浏览器会把 key 保存到 localStorage 和一年期 cookie 中，正常刷新不会再次询问。

`/connect` 二维码页面只允许从运行 Mobile Web 的电脑本机访问。二维码把 access key 放在 URL fragment 中，因此 key 不会作为页面请求的一部分发回服务器。

如果希望手机始终打开固定 LAN 地址，请在启动 Mobile Web 前设置 `CODEX_MOBILE_PUBLIC_BASE_URL`：

```powershell
$env:CODEX_MOBILE_PUBLIC_BASE_URL = "http://192.168.1.100:8787"
```

仍可手动登录：

1. 从运行服务器的机器复制生成的 access key。
2. 在手机/浏览器上打开 `http://<computer-ip>:8787`。
3. 在登录页粘贴 key。

读取 key：

Windows PowerShell:

```powershell
Get-Content ".\.runtime\access_key"
```

直接复制 key 到 Windows 剪贴板：

```powershell
Get-Content ".\.runtime\access_key" | Set-Clipboard
```

macOS:

```bash
cat ./.runtime/access_key
```

直接复制 key 到 macOS 剪贴板：

```bash
cat ./.runtime/access_key | pbcopy
```

如果 key 文件还不存在，请先启动一次服务器。它会在启动过程中创建。

### 可选自定义 key

在可信私有网络中做短时间演示时，可以用 `CODEX_MOBILE_KEY` 指定自己的 key。请使用不容易猜测的值；不要在不可信网络上使用弱共享密码。

Windows:

```powershell
$env:CODEX_MOBILE_KEY = "replace-with-a-random-private-key"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start-codex-mobile-web.ps1 -HostAddress 0.0.0.0 -Port 8787
```

macOS:

```bash
export CODEX_MOBILE_KEY="replace-with-a-random-private-key"
npm start
```

设置 `CODEX_MOBILE_KEY` 后，该服务器进程会使用环境变量中的值，而不是 key 文件。

只应在隔离的本地测试中禁用认证：

Windows:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start-codex-mobile-web.ps1 -NoAuth
```

macOS:

```bash
CODEX_MOBILE_DISABLE_AUTH=1 npm start
```

不要把未认证服务器暴露到公共网络。

## 上传

Composer 支持图片和文件。

默认上传目录：

- Windows/macOS: `<repo>/.runtime/uploads`

环境变量覆盖：

```bash
CODEX_MOBILE_UPLOAD_DIR=/path/to/uploads
CODEX_MOBILE_MAX_UPLOAD_BYTES=67108864
CODEX_MOBILE_MAX_UPLOAD_FILES=12
```

行为：

- 图片会作为 `localImage` input item 发送给 Codex。
- 图片消息会在 Web UI 中居中渲染为缩略图。
- 非图片文件会保存到本地，并在消息文本中以绝对路径引用，使 Codex 能通过普通文件访问读取。
- 上传文件内容属于本地运行态数据，不应提交。

## 界面说明

- 首页显示最近工作区和最近线程。
- 侧边栏菜单 header 包含一个紧凑的设置按钮。设置面板中包含主题控制（`跟随系统` / `深色` / `浅色`）和字体大小控制（`小字` / `标准` / `大字` / `特大` / `超大`），两者使用一致的 segmented-button 样式。
- 主题和字体大小选择会保存在浏览器中。主题会更新页面 theme color 元数据；iOS PWA 状态栏颜色变化可能需要关闭并重新打开已安装应用。浅色主题使用略暖的页面背景，使日间视图不那么偏冷灰，同时保持卡片和控件清晰。字体大小会影响对话文本、Markdown、代码/表格内容、审批详情和 composer 输入。
- 侧边栏 header 也会显示应用版本/更新 pill，以及同尺寸的 `Restart` 按钮。登录后，Mobile Web 会在后台检查配置的 GitHub remote。如果远端分支领先，版本 pill 会变成更新动作；点击后先确认，只执行干净的 fast-forward 更新，然后退出 Node listener，让现有启动 supervisor 从更新后的文件重新启动。`Restart` 按钮与 Git 自更新分离，点击后也会先确认，再重启本地 Mobile Web shared chain。
- 当对话可滚动且用户不在最新消息位置时，composer 上方会显示一个向下浮动按钮。点击后会直接跳回最新 turn；普通渲染仍会避免在用户阅读历史内容时强制改变滚动位置。
- 长对话如果因为恢复、切换线程或手动滚动停在历史消息中间，页面会在输入框上方显示“回到底部”浮动按钮。按钮只在当前线程已加载、内容可滚动且不在底部时出现；点击后立即回到最新 turn。用户阅读历史内容时，普通刷新仍不会强制自动滚到底部。PWA/手机浏览器如果仍显示旧界面，需要刷新一次或等待新的 service worker 缓存 `codex-mobile-shell-v36` 激活。
- 在手机和平板竖屏/触控布局中，侧边栏菜单不是常驻的：主对话区占满视口，用户点击左上角菜单按钮后才打开菜单。宽桌面布局保留常驻侧边栏。对于空间足够的粗指针横屏平板，Mobile Web 使用双栏布局，左侧常驻侧边栏，右侧完整对话区。
- 在粗指针横屏平板上，composer 使用视口内的两行紧凑布局：第一行显示 runtime 指示和额度，第二行显示附件/输入/发送。分栏布局会约束侧边栏和主面板高度，使 composer 始终位于可见应用区域内。
- 在移动/触控布局中，从屏幕左边缘向右滑动会立即打开 session 列表，不等待网络刷新。如果已有 session 列表数据新于 60 秒，Mobile Web 会立即复用；较旧列表会先打开，再在后台静默刷新。
- 线程列表和线程详情会监控 rollout JSONL 大小。默认 `200MB` 阈值下，Mobile Web 会显示上下文大小警告，并提供同工作区续接动作。当前线程大小的警告可跳过；如果该线程后续继续增长并超过已记录大小，警告会再次出现。用户确认后，该动作会先要求源线程写出线程专属 handoff 文件，再创建带源名称/日期后缀的续接线程，发送限定范围的 bootstrap 消息，然后归档源线程。
- 续接 bootstrap 消息会明确携带源线程元数据、rollout 大小、继承的 runtime settings、源线程生成的 handoff 文件、受限续接 lineage、最近可见 turn 摘要，以及当前工作区 `.agent-context/PROJECT_CONTEXT.md` / `.agent-context/HANDOFF.md` 摘录。它不会固定注入私有/公开 GitHub 发布规则；只有当前工作区上下文或源线程 handoff 表明相关时才会出现。
- 线程列表行支持左滑露出 `归档` 动作，适用于任何可见线程。这是直接归档快捷方式，不再从左滑行启动 rollout 续接。
- 水平滑动后，左滑动作会保持展开，直到用户点击卡片、点击动作、打开另一行或刷新列表。移动浏览器可能在触摸手势后发出合成点击，因此 UI 会吞掉同一次手势产生的点击，避免刚展开就立即关闭。
- 长按 session 行会打开移动端 action sheet，包含重命名和续接动作。长按期间该行会禁用意外系统文本选择，但重命名输入框仍允许正常选择和编辑文本。
- Agent 回复包含 `复制全文` 动作。Markdown 代码块和命令/输出详情块包含较小复制按钮，方便用户在 iOS 上无需手动选择即可复制结构化文本。

### Rollout 压缩续接

当线程的 rollout JSONL 达到阈值时，界面按钮显示为“压缩续接”。默认提醒阈值是 `200MB`，可用 `CODEX_MOBILE_ROLLOUT_WARNING_BYTES` 覆盖。详情页提示可以点“跳过”暂时隐藏；隐藏记录按“线程 id + 当前 rollout 大小”保存，因此该线程继续增长后会再次提示。确认“压缩续接”后，Mobile Web 会先在旧线程中启动一个交接整理 turn，要求旧线程把本线程真实的交接重点写入当前工作区的 `.agent-context/thread-handoffs/<id>.md` 文件。该文件必须只总结源线程和当前工作区相关的目标、已完成事项、未完成事项、关键文件、验证结果和风险。

线程详情读取还有一个单独的性能阈值：`CODEX_MOBILE_THREAD_DETAIL_ROLLOUT_MAX_BYTES`，默认 `32MB`。当 rollout 超过这个值时，Mobile Web 不再先走昂贵的完整 `thread/read`，而是优先使用有数量上限的 `thread/turns/list` 读取最近 turns。这个阈值故意低于 `200MB` 的界面提醒阈值：例如几十 MB 到一百多 MB 的线程可以更快切换进入，但不会提前显示“压缩续接”警告。只有达到 `200MB` 提醒阈值后，界面才提示压缩续接。

旧线程写出交接文件后，Mobile Web 会尽量确认旧线程交接 turn 已完成，然后才创建同工作区的新续接线程，并在首条 bootstrap 消息中带入源线程 ID、标题、工作区、rollout 路径和大小、运行权限摘要、源线程交接文件、续接 lineage、最近源线程上下文，以及当前工作区 `.agent-context/PROJECT_CONTEXT.md` / `.agent-context/HANDOFF.md` 摘录。bootstrap 不再固定注入其他工作区或无关线程的发布/提交规则；只有当前工作区上下文或源线程交接文件明确涉及这些规则时，新线程才应加载它们。前端不会为了发起续接而强制打开源线程，避免源线程过大时先卡在 thread detail 读取；续接任务会通过 job 状态显示当前阶段，手机页面刷新后也会用本地保存的 job id 尝试恢复查询，完成后自动切到新线程。

这个动作不会原地改写或裁剪旧 rollout 文件；它通过“源线程写交接文件 + 新续接线程 + 旧线程归档”降低后续交互需要读取的历史文件体积。旧线程在交接文件生成且续接线程启动成功后才会归档，仍可从归档记录中找回。首条 bootstrap 会要求新线程先读取源线程交接文件，再读取工作区持久上下文，并显式避免确认与当前工作区无关的发布或提交规则。续接成功后，服务端还会把 `newThreadId -> sourceThreadId -> handoffFile` 追加到 `.agent-context/thread-handoffs/index.jsonl`；下一次继续压缩时，bootstrap 会带入最多几层 lineage 摘要，并明确要求 Agent 在历史事实、风险、未完成事项或架构判断不确定时先读取 lineage 指向的 handoff 文件，而不是凭当前上下文猜。

新版 Codex app-server 已固定使用 limited history persistence，并忽略旧的 `persistExtendedHistory` 参数。Mobile Web 不再发送该废弃参数；长线程连续性依赖上述 handoff 文件、lineage 和 bootstrap 上下文，而不是依赖 app-server 保留完整历史。

交接文件和 lineage index 都属于本地运行态资料。创建交接目录时，服务端会在 `.agent-context/thread-handoffs/.gitignore` 写入忽略规则，防止这些自动生成的 Markdown/JSONL 资料被误提交。

线程列表中的任意线程都可以向左滑动露出 `归档` 按钮，用于直接归档不再需要显示的会话。这个动作会先弹出确认提示，确认后调用 `/api/threads/<threadId>/archive`，成功后刷新列表；如果归档的是当前打开线程，前端会清空当前详情视图并回到未选中状态。主动压缩续接不再放在线程行左滑动作里，仍保留在超阈值详情提示和长按菜单动作中。

左滑展开后，`归档` 按钮会保持可见，直到用户点击该按钮、点击线程卡片收起、打开另一行，或者刷新线程列表。移动浏览器在触摸滑动后可能补发一次合成点击，前端会吞掉这次同手势点击，避免按钮刚露出就被立即收起。

iOS/PWA 的横滑手势使用 Touch Events 路径处理；如果系统在横滑过程中发出 `touchcancel` / `pointercancel`，前端会根据最后一次横向位移完成展开判定，而不是直接收起按钮。

- 右上角计时器显示当前 turn 已运行时间，格式为 `本轮 HH:MM:SS`。
- turn 活动中计时器为红色，完成后变为弱化样式。
- turn 活动中，计时器可能附加紧凑活动标签，例如 `思考`、`输出`、`命令`、`文件`、`工具`、`搜索`、`同步` 或 `等待批准`。
- 计时器使用固定宽度的已用时间片段，因此活动标签长度变化不会挤动 `本轮 HH:MM:SS` 文本。
- 最新 turn 完成后，计时器切换为弱化样式并显示 `已结束`，不再显示进行中活动标签。
- Live reasoning 不渲染为对话行。
- 命令/文件/工具活动显示为紧凑 operation card。
- 连续的命令/文件 operation 更新只显示最新 operation card，除非两个 operation 之间出现了普通可见内容。
- 左滑 Subagent 状态面板显示当前 live turn 中的 Subagent；即使该 live turn 里的 spawn-call 行已经完成/关闭，也仍视为当前状态，因为子 Agent 可能在 spawn call 关闭后继续运行。旧历史 Subagent 记录会被省略，避免长协作会话显示大量过期条目。
- 页面刷新提示受完整 app-shell 预检控制。浏览器必须先获取并填充目标 shell cache，包含新的 HTML、CSS、JavaScript 模块、manifest、service worker 和图标，然后才显示提示；点击提示时会重复检查，并只在目标缓存就绪后刷新。
- Composer 以四个紧凑 runtime card 显示模型、推理强度、权限和额度。
- 模型、推理强度和权限可在发送前修改。已有线程发送会在下一次 `turn/start` 中提交所选值；新线程首条消息会在创建并启动第一个 turn 时提交所选值。
- 当 app-server 发送 rate-limit 更新时，composer 会把 5 小时额度和周额度显示为两个独立、带重置时间感知的 chip。rate-limit 更新按模型 key 缓存，移动端额度显示跟随当前选择的 composer 模型。
- 发送按钮遵循 Codex Desktop 行为：活动 turn 中 composer 为空时显示 `Stop`；输入文本或添加附件后切回 `Send`。
- 消息提交缓慢或失败时，UI 会显示明确的发送中/失败状态，保留文本和附件以便重试，并向 `/api/client-events` 记录紧凑客户端事件用于诊断。当后端错误文本表明额度耗尽时，quota/rate-limit 失败会规范化为模型相关的“额度不足，请切换模型后重试”消息。
- Composer 草稿按线程和新线程工作区保存在浏览器中。文本使用 `localStorage`，附件在可用时使用 IndexedDB；只有成功提交后才清除已提交草稿。
- 发送按钮有受保护的点击路径和短 watchdog。如果点击没有提交或请求卡住，Mobile Web 会报告该情况，而不是强制完整重载会话，从而降低网络或 app-server 延迟时的“假死”感。
- 后台线程从 running 变为 completed/unread 时，Mobile Web 可以在已打开的浏览器会话中播放短本地完成提示音或触觉反馈。Web Push 仍是跨设备/后台通知路径。
- 消息输入框使用 `contenteditable` textbox，而不是原生 `textarea`，以减少 iOS 浏览器额外输入工具栏。Enter 发送；Shift+Enter 插入换行。
- Web 应用在发送、切换线程、刷新和移动端前台恢复后避免程序化聚焦 composer。只有用户明确点击消息输入框时才应打开移动键盘。
- 重新安装 PWA 后，Web Push 按钮会在初始化时从隐藏状态恢复显示，并根据当前环境显示“启用通知”“发送测试通知”“需要 HTTPS”“不支持”或“通知已阻止”。如果按钮提示需要 HTTPS，请确认手机端通过 HTTPS 地址打开；如果提示已阻止，需要到系统/浏览器站点权限里重新允许通知。

### 2026-05-10 公开版发布说明

本次公开版发布同步了最近一批移动端体验和 PWA 稳定性修正，重点是让公开仓库部署者在重新安装 PWA、启用推送和浅色主题使用时获得与当前私有验证版本一致的行为。

- PWA 安装仍保持全屏 `standalone` 模式，并在 manifest 中加入稳定 `id: "/"`、`display_override` 和 `launch_handler` 偏好。支持该能力的浏览器会更倾向于聚焦或导航已有客户端，降低重复打开独立 PWA 窗口的概率；不支持的浏览器会忽略该字段。
- 入口恢复提示保持关闭状态。进入网页/PWA 时不会显示 `Codex / 正在恢复界面 / 继续进入` 之类的覆盖提示，避免正常刷新时被旧页面提示打断。
- Web Push 通知点击逻辑调整为：优先聚焦已有 Mobile Web 窗口；如果必须新开窗口，则先打开 `/`，再通过 service worker 消息把目标线程 id 交给前端切换。这样可以减少 `/?thread=...` 被移动端 PWA 当作新启动目标的机会。
- 重新安装 PWA 后，通知按钮会显式移除初始 `hidden` 状态。按钮不再因为干净安装的 HTML 初始 class 而消失，用户可以继续看到当前通知能力状态并重新注册 Web Push。
- 浅色主题主背景从偏冷灰调整为更暖的浅色底色，并同步早期 `theme-color`，减少进入浅色模式时顶部颜色和页面背景不一致的闪动。
- 公开版包版本升到 `0.1.2`，便于已经部署的实例通过更新提示和版本号确认这次发布已经生效。
- 公开版 service worker 缓存升级到 `codex-mobile-shell-v14`。已安装到主屏幕的旧 PWA 可能需要关闭后重新打开，或等待 service worker 激活后再刷新一次，才能完全拿到新的 HTML、CSS、JS 和推送点击逻辑。

### 2026-05-11 公开版发布说明

本次公开版发布合入了 iPad 横屏双栏布局优化。它只改变较宽触控横屏设备上的菜单呈现方式，不改变手机、窄屏、iPad 竖屏和桌面端的主要交互。

- iPad 或类似触控平板在横屏、宽度至少约 `900px` 且高度至少约 `600px` 时，会显示左侧常驻 session/sidebar 和右侧对话区。这样横屏使用时可以直接切换线程，不需要每次点左上角菜单。
- 手机、窄屏窗口和 iPad 竖屏仍然使用抽屉式侧栏；主对话区继续占满屏幕，左边缘右滑和左上角菜单按钮仍按原逻辑打开 session 列表。
- 前端 JavaScript 的“是否抽屉模式”判断与 CSS 断点保持一致，避免横屏平板上 CSS 已经显示双栏、JS 仍按抽屉状态处理的错位。
- 横屏双栏模式下隐藏移动端菜单按钮，减少顶部栏上的重复入口；桌面宽屏的常驻侧栏行为不受影响。
- 公开版 service worker 缓存升级到 `codex-mobile-shell-v15`。已经安装到主屏幕或浏览器缓存中的旧版本可能需要刷新一次，或等待新的 service worker 激活后，才能拿到这次布局 CSS 和前端 JS。

### 2026-05-11 公开版发布说明（续）

本次公开版继续合入剩余移动端改动（PR #14、#15、#16、#17、#19），重点覆盖线程创建入口、移动端交互反馈、线程切换诊断和模型/推理只读策略。

- 新增移动端侧栏“新建对话”入口：可先选 workspace，再发送首条消息创建新会话；workspace 下拉在手机端使用可滚动自定义列表，避免被底部输入区遮挡。
- 运行中追加输入增加“引导”反馈：当当前 turn 正在运行且输入框有内容时，发送按钮显示为“引导”，并提供“引导中/已送达/失败/完成”状态提示，降低误判为卡顿的概率。
- 增加线程切换与恢复诊断事件：记录 `thread_switch_*`、`mobile_resume_slow`、`mobile_resume_error` 等客户端事件，便于和服务端日志对齐分析卡顿位置。
- 手机端 Model/Reasoning 改为只读展示：从当前线程或默认运行时读取显示值，不再在手机端提供可编辑下拉，也不再在消息发送、压缩续接、新建对话首条消息中提交 `model/effort` 字段。
- mux 与 server 增加同步健康日志和日志裁剪，降低长时间运行后的日志膨胀风险并提高排障可见性。
- 本批前端资源较多，公开版 service worker 缓存升级到 `codex-mobile-shell-v16`。已安装 PWA 或命中旧缓存的浏览器需要刷新一次或等待 service worker 激活后再验证最新界面。

### 2026-05-11 公开版发布说明（续二）

本次公开版继续合入 PR #21、#22、#23，重点是 iPad 横屏输入区稳定性、线程切换卡顿优化，以及桌面端错过通知后的补发能力。

- iPad 横屏（粗指针 + landscape）下，Composer 改为两行紧凑布局：第一行展示运行时控制与额度，第二行展示附件/输入框/发送，避免分屏宽度下控件挤压或遮挡。
- 新增横屏输入时的键盘避让逻辑：基于 `visualViewport` 计算键盘占用高度，在平板横屏聚焦输入框时抬升 Composer，减少键盘覆盖输入区的问题。
- 线程切换与刷新链路增加中止控制：切换线程会终止旧的 detail refresh/poll 请求，避免慢请求回写覆盖当前线程，降低“切线程后还在等上一线程返回”的卡顿感。
- 轮询节奏改为分级退避：短时间稳定后自动放慢刷新频率，减少无效请求和前端负担，同时保持活跃线程的及时更新。
- mux 重放策略更新：桌面端现在默认也参与历史通知重放；同时 replay buffer 改为缓存完整通知，再按客户端类型做发送时裁剪，避免桌面端重连后缺失关键 turn/item 事件。
- 新增回归测试：`test/tablet-layout.test.js`、`test/mobile-polling.test.js`、`test/protocol.test.js`，分别覆盖平板横屏布局、切线程中止逻辑、桌面端重放补发行为。
- 公开版 service worker 缓存升级到 `codex-mobile-shell-v17`。已安装 PWA 的设备可能需要刷新一次或等待新 service worker 激活后再验证以上改动。

### 2026-05-11 公开版发布说明（续三）

本次公开版合入 PR #18，并按当前指令以 PR 的交互为准：线程列表左滑动作从“压缩续接”改为“归档”。这会覆盖上一版在线程行左滑里提供主动续接的行为。

- 线程列表行左滑后显示 `归档` 按钮。点击后先确认，确认才会调用后端归档接口，避免误触直接隐藏会话。
- 新增 `POST /api/threads/<threadId>/archive`。后端优先通过 app-server `thread/archive` 执行归档；如果线程已经归档、找不到或本地状态已经显示隐藏，会把这类情况视为幂等成功。
- 线程列表过滤增强：服务端会读取 `state_5.sqlite` 中的 archived 状态、`archived_sessions` 目录、以及 `.jsonl.bak/.backup/.old` 这类备份 rollout 路径，把已归档或备份会话从可见列表里排除。
- 前端同步隐藏 `.jsonl.bak/.backup/.old` 备份 rollout，减少弱网络或本地状态回退时重新显示备份会话的概率。
- 保留超阈值详情页里的“压缩续接”流程，也保留长按菜单里的续接入口；本次只改变线程行左滑动作。
- 新增 `test/thread-archive.test.js`，覆盖左滑归档选择器、后端归档路由、以及合并后只保留一个 `mergeThreadStateFromStateDb` 的静态回归检查。
- 公开版 service worker 缓存升级到 `codex-mobile-shell-v18`。已安装 PWA 的设备需要刷新或等待新 service worker 激活后，才能看到左滑按钮文案和行为变化。

### 2026-05-11 公开版发布说明（续四）

本次公开版合入 PR #24 和 PR #25。PR #25 已包含 PR #24 的提交，因此以 PR #25 为主合并；PR #24 的 iPad 横屏 Composer 溢出修复也包含在本次提交中。

- iPad 横屏双栏布局再次收紧：左侧栏宽度改为 `clamp(340px, 36vw, 400px)`，主区和侧栏都设置 `min-height: 0` / `max-height: 100%`，避免分屏或横屏时 Composer 溢出可视区域。
- 移除上一版基于 `visualViewport` 的 Composer 键盘抬升逻辑，改为通过稳定的网格高度和容器约束控制布局；这减少了横屏输入时由 transform 引起的额外位移风险。
- Composer 顶部控制区改为固定高度 chip/card 布局：Model 和 Reasoning 合并为一个只读字段，Permission 改为只读字段；手机端不再提交 `permissionMode`，避免移动端运行权限和桌面端线程设置不一致。
- 额度显示从 `5小时 | 周额度` 的单行文本改为两个独立 quota chip，显示剩余额度和短格式重置时间，并根据剩余比例显示正常、警告、危险三种颜色。
- 手机窄屏下隐藏单独的 Permission chip，把模型、推理和权限压缩到一个状态 chip 内；两个额度 chip 保持同一行显示，减少 Composer 控件换行和挤压。
- 新增 `test/composer-quota.test.js`，并更新 `test/tablet-layout.test.js`，覆盖 Composer chip、quota chip、手机布局、平板横屏布局和固定高度控制。
- 公开版 service worker 缓存升级到 `codex-mobile-shell-v34`。已安装 PWA 的设备需要刷新或等待新 service worker 激活后，才能拿到新的 Composer CSS/JS。

### 2026-05-12 公开版发布说明

本次公开版调整 macOS 一键 shared launcher 的自动端口选择逻辑，避免 Codex Mobile Web 在未显式指定端口时落到常见的相邻服务端口 `8797`。在同一台机器上同时部署多个本地 Agent Web 服务时，每个服务必须使用不同监听端口，外层 Tailscale Serve / 反向代理也必须指向对应服务的实际端口。

- `start-codex-shared-mobile-macos.sh` 新增默认保留端口列表，默认值为 `8797`。自动端口模式仍从 `8789` 到 `8899` 里选择第一个可用端口，但会跳过保留端口。
- 新增 `CODEX_MOBILE_RESERVED_PORTS` 环境变量、`--reserved-ports <csv>` 参数和 `--no-reserved-ports` 开关。部署者可以按实际环境增加保留端口，例如 `CODEX_MOBILE_RESERVED_PORTS=8797,8787`；如果确实要允许所有端口参与自动选择，可以显式关闭保留列表。
- 如果用户显式传入 `--port 8797`，脚本会直接报错说明该端口被保留，而不是继续启动到可能与其他服务混淆的目标端口。
- Windows 默认启动脚本和 Node 服务默认端口仍是 `8787`。本次只改变 macOS 一键 shared launcher 的自动端口选择策略，不改变已有手动指定端口的部署方式。
- 部署后需要同时检查两层端口：本地监听端口用 `lsof` / `netstat` / `Get-NetTCPConnection` 确认；Tailscale Serve 或其他反向代理的 target 必须指向 Codex 的实际端口，例如 `127.0.0.1:8787` 或脚本打印出的自动端口。

本次公开版同步还加入了移动端禁用页面缩放的行为，避免 iOS/PWA 或移动浏览器因为双击、捏合手势把整个应用页面放大，导致 Composer、顶部栏和线程内容错位。阅读尺寸应通过应用内字体大小设置调整，而不是依赖浏览器页面缩放。

- `public/index.html` 的 viewport 锁定为 `minimum-scale=1`、`maximum-scale=1`、`user-scalable=no`，并保留 `viewport-fit=cover` 以继续适配 iOS 安全区。
- 页面最早期脚本会拦截 WebKit 的 `gesturestart` / `gesturechange` / `gestureend`、`dblclick` 和短时间双击 `touchend`，用于覆盖 iOS Home Screen / Safari 中 viewport 规则不完全生效的情况。
- `public/styles.css` 在根页面上设置 `touch-action: pan-x pan-y`，保留正常上下滚动、左右滑菜单/线程手势，但不允许浏览器把手势解释成页面缩放。
- `public/sw.js` 的 PWA shell cache 升级到 `codex-mobile-shell-v35`。已经安装到主屏幕或命中旧缓存的客户端需要刷新一次、关闭重开，或等待新的 service worker 激活后，才能拿到禁用缩放的 HTML/CSS/JS。
- 新增 `test/mobile-viewport.test.js`，覆盖 viewport 锁定、早期手势拦截、根 touch-action 以及 service worker cache 版本，避免后续公开版/私有版同步时丢失这类移动端约束。
- 公开版包版本升到 `0.1.3`，方便已经部署的实例通过版本号和更新提示确认本次端口保留与禁用页面缩放发布已经生效。

本次公开版追加澄清自更新完成后的重启行为。实际更新流程已经能完成 fast-forward 并退出旧 Node 服务；如果部署方式没有外部监督进程，页面会断开连接并停在“已更新但服务未重新启动”的状态，需要在部署机手动执行原来的启动命令。

- 自更新可用提示不再简单写成“点击后拉取并重启”，而是说明更新后服务会退出，并依赖 Windows 启动任务、windowless supervisor 或 macOS shared launcher 拉起。
- 点击更新前的确认框增加手动部署说明：`node server.js`、`npm start` 或一次性 shell 启动没有自动重启能力，更新成功后需要人工重启。
- 更新已应用后的版本 pill 文案从“重启中…”调整为“等待重启…”，避免误导用户以为当前 Node 进程自己还在完成重启。
- 连接状态会在更新成功后提示“如连接断开且未自动恢复，请在部署机手动重启”，对应用户在另一台部署机上观察到的实际现象。
- 新增 `test/app-update.test.js`，覆盖前端提示和 README 中关于 supervisor/manual restart 的说明，避免后续同步时退回含糊文案。
- 公开版包版本升到 `0.1.4`，便于已部署实例通过版本号确认本次自更新提示修正已生效。

### 2026-05-14 公开版发布说明

本次公开版发布同步两项移动端显示修复，重点是让公开部署在手机大字体和协作 Agent 场景下保持可读、可操作。

- 新增 `collabAgentToolCall` 的专门渲染。过去这类协作 Agent 调用会按未知项目直接展开完整 JSON，手机屏幕上会出现很长的工具调用结构；现在会显示为紧凑的“协作 Agent”卡片，优先展示工具名、状态、Agent、线程和任务摘要。
- 原始 JSON 没有丢弃。需要排查时，可以展开卡片里的“原始 JSON”详情并复制完整内容；正常阅读时默认折叠，避免阻断对话流。
- 手机端 Composer 的额度卡片做了轻量布局修正。四个运行时卡片仍保持接近等宽，只给右侧额度卡片增加少量宽度，并压缩额度内部间距，解决大字体下周额度百分号被截断的问题。
- 额度详情面板和现有 5 小时 / 周额度数据来源不变；本次只调整窄屏摘要显示，不改变后端限额解析、模型限额分组或发送逻辑。
- 公开版 service worker 缓存升级到 `codex-mobile-shell-v42`。已经安装到主屏幕的 PWA 可能需要刷新、关闭重开，或等待新 service worker 激活后，才能拿到新的 CSS/JS。
- 公开版包版本升级到 `0.1.5`，便于部署者通过版本号和自更新提示确认本次前端显示修复已经生效。

### 2026-05-14 公开版发布说明（续）

本次公开版发布继续同步移动端对话阅读体验修复，重点处理长 turn 结束后难以回到回复内容、以及 live 输出期间用户手动滚动会被自动贴底覆盖的问题。

- 新增“回到本轮回复”的向上浮动按钮。它只在当前线程最近一轮刚完成、页面已经在底部附近、且本轮最后一条 Codex 回复位于可视区上方时出现；点击后会定位到本轮最后一条 `agentMessage`，方便从底部回到总结/回复内容。
- 保留原有“回到底部”的向下按钮。不在底部时仍显示向下按钮；用户点击后会回到底部，并恢复当前 turn 的自动贴底行为。
- live 输出期间新增手动滚动识别。用户在对话区 touch、pointer 或滚轮滚动后，如果当前 turn 仍在输出，后续增量不会继续强制滚到底部；这能保留用户正在查看的回执位置。用户自己回到底部或点击向下按钮后，自动贴底恢复。
- 手机端额度摘要继续保留 5 小时额度和周额度之间的紧凑分割点，并维持上一版的窄屏宽度修正，避免大字体下周额度百分号被截断。
- 公开版 service worker 缓存升级到 `codex-mobile-shell-v43`。已经安装到主屏幕的 PWA 需要刷新、关闭重开，或等待新的 service worker 激活后，才能拿到新的滚动控制脚本和样式。
- 公开版包版本升级到 `0.1.6`，便于部署者通过版本号和自更新提示确认本次移动端滚动行为修复已经生效。

### 2026-05-14 公开版发布说明（续二）

本次公开版发布调整“回到本轮回复”的触发逻辑。上一版按钮会根据最近完成的 turn 自动出现，后台线程刚完成后切换进去也可能出现；这与实际阅读动作不完全一致。本版改为只在用户主动向上滚动当前对话区后出现，表示用户明确想从底部回看本轮回答内容。

- “回到本轮回复”按钮不再因为线程刚完成、线程未读或切换到后台完成线程而自动显示。进入线程后如果没有手动向上滚动，页面只保留正常的底部阅读状态。
- 用户在当前 live turn 或最近完成的最新 turn 中手动向上滚动时，前端会记录本轮回答锚点，然后显示向上浮动按钮。点击后定位到本轮第一条 `agentMessage`，也就是本次回答的起始位置；如果没有 `agentMessage`，再回退到本轮第一个非用户、非 live-operation 项。
- 按钮仍然限制在近期上下文内：当前正在输出的 turn 可以触发；已完成 turn 只在现有 10 分钟窗口内触发，避免很久以前的旧会话随便上滑也出现本轮跳转提示。
- “回到底部”向下按钮和“回到本轮回复”向上按钮现在可以同时存在。向上按钮在样式上向左错开，避免两个浮动按钮重叠；点击向下按钮会清掉本轮回复跳转状态。
- live 输出期间的手动滚动暂停自动贴底行为继续保留。本次只是调整向上跳转按钮的显示条件和跳转目标，不改变发送、线程读取、额度显示或后端 app-server/mux 行为。
- 公开版 service worker 缓存升级到 `codex-mobile-shell-v44`。已经安装到主屏幕的 PWA 需要刷新、关闭重开，或等待新的 service worker 激活后，才能拿到新的滚动按钮脚本和样式。
- 公开版包版本升级到 `0.1.7`，便于部署者通过版本号和自更新提示确认本次滚动按钮逻辑修正已经生效。

### 2026-05-14 公开版发布说明（续三）

本次公开版发布集成两个公开 PR：`#31 刷新线程详情标题来源` 和 `#32 隐藏不可用的推送入口`。目标是减少移动端列表/详情显示滞后，并降低普通 HTTP 局域网部署时的通知入口噪音。

- 线程详情读取现在会在已有 `state_5.sqlite` 或刚创建线程缓存摘要时，再尝试从 app-server 的 `thread/list` display summary 刷新标题、preview、cwd、updatedAt 和 status。这样移动端详情页更容易显示 app-server 当前标题，而不是停留在本地旧摘要。
- 这次刷新只合并展示字段，不覆盖 model、reasoning、sandbox、approval 等运行时字段。运行时继承和发送参数仍以本地状态/线程上下文为准，避免标题刷新影响后续 turn 的模型、推理等级或权限设置。
- 菜单里的 Web Push 通知按钮在不可用场景下会直接隐藏：包括服务端未启用 Push、当前页面不是安全上下文、或浏览器本身不支持 Push。普通局域网 HTTP 使用时不再显示一整行 `HTTPS required` 之类的提示。
- HTTPS 且浏览器支持 Push 时，通知入口仍保留原有行为：可以启用通知、发送测试通知，或在系统权限拒绝时显示被阻止状态。
- 新增 `test/thread-title-source.test.js`，覆盖详情页展示字段刷新和运行时字段不混合；`test/mobile-viewport.test.js` 增加不可用 Push 入口隐藏的静态回归测试。
- 公开版 service worker 缓存升级到 `codex-mobile-shell-v45`。已经安装到主屏幕的 PWA 需要刷新、关闭重开，或等待新的 service worker 激活后，才能拿到本次前端显示变化。
- 公开版包版本升级到 `0.1.8`，便于部署者通过版本号和自更新提示确认本次 PR 集成已经生效。

### 2026-05-16 公开版发布说明

本次公开版发布同步近期移动端会话体验修正，并把 Web Push 的 Sub Agent 完成通知过滤改成更保守的服务端判定。

- 页面资源更新提示现在必须先确认新版本 app shell 资源已经完整写入目标 `codex-mobile-shell-*` 缓存，点击刷新时也会再次预检。这样可以避免只刷新了版本号、但 JS/CSS 仍来自旧缓存时出现未套样式的页面。
- 移动端输入栏回到正常底部布局流。无键盘时不再用 `visualViewport.height` 覆盖 `--app-height`，手机 composer 不再使用固定定位，从而减少 iOS/PWA 下输入栏悬空和底部留白。
- 侧边栏版本号旁新增同尺寸 `Restart` 按钮。点击后先确认，再调用 `POST /api/restart/shared-chain` 手动重启 Mobile Web shared chain；该动作只重启 Mobile Web、shared mux 和本地 app-server，不重启 WSL、Codex Desktop 或其它本机服务。原每日 `Codex Mobile Web Shared Chain Restart` 计划任务已取消。
- 当前线程的 Sub Agent 面板保持“当前进行中”视角。左滑打开后只看当前 live turn 相关的协作 Agent 状态，不再扫描历史完成记录，避免长协作会话里出现大量旧 Agent。
- Web Push 完成通知现在要求 `turn/completed` 能解析到已知主线程 id，并且该线程不能是 `thread_spawn_edges` child，也不能带 `agent_nickname` / `agent_role`。解析不到线程、SQLite 查询失败、查到未知 UUID/turn id，都会跳过通知，避免 Sub Agent 完成以 UUID 标题推到 iOS 通知中心。
- 后端 SQLite 读取改用 `adapters/sqlite-cli.js`，会优先使用 `CODEX_MOBILE_SQLITE3_EXE`，并覆盖常见 WinGet/Platform Tools `sqlite3.exe` 路径，减少隐藏启动环境 PATH 不一致导致的 Sub Agent 判定漏查。
- 公开版版本升到 `0.1.9`，PWA shell 缓存升到 `codex-mobile-shell-v60`。已安装到主屏幕的 PWA 需要刷新、关闭重开，或等待新 service worker 激活后，才能拿到本次前端和缓存策略变更。

### 2026-05-18 公开版发布说明

本次公开版发布修正 iPhone 和 iPad 竖屏下偶发的半屏显示问题。现象是对话区和 Composer 只占据屏幕上半部分，下面留下大块空白，通常出现在 iOS/PWA 键盘、前后台或竖屏恢复之后。

- 前端新增 `public/viewport-metrics.js`，把 `visualViewport` / layout viewport / 输入焦点的判定独立出来，并补充单元测试覆盖过期半屏视口。
- `--app-height` 现在只有在 `input`、`textarea` 或 `contenteditable` 真正持有键盘时，才会使用缩小后的 `visualViewport` 高度。
- 如果 iOS/PWA 在键盘关闭后仍回报半屏 `visualViewport`，页面会回退到完整 layout viewport，避免 app 网格固定在上半屏。
- 页面刷新预检、service worker app shell 缓存和服务端 build hash 都已包含 `viewport-metrics.js`，确保刷新提示只有在新资源完整可用后才触发。
- 公开版 PWA shell 缓存升到 `codex-mobile-shell-v61`。已安装到主屏幕的 PWA 需要点页面刷新提示、关闭重开，或等待新的 service worker 激活后，才能拿到本次竖屏高度修正。

### 2026-05-19 公开版发布说明

本次公开版发布修正移动端对话区在两类场景下离开底部的问题：发送消息后新内容偶尔停在会话中段，以及横屏后再切回竖屏时本来位于最新内容的会话没有保持在底部。

- 前端新增 `public/conversation-scroll.js`，把“是否接近底部”、发送后的底部跟随、视口变化后的底部跟随拆成可测试的小模块；`public/app.js` 只负责接入当前线程状态和 DOM 滚动。
- 当前线程发送消息成功发起后，会进入短时间的同线程底部跟随窗口。后续用户消息、turn start、首段输出或键盘/Composer 高度变化触发重绘时，页面会继续回到底部，避免停在会话中段。
- `orientationchange`、窗口 `resize`、`visualViewport.resize` 和 `visualViewport.scroll` 也会触发短时间底部跟随，但只在当前线程当前或最近确实位于底部时生效；如果用户已经手动滚动查看历史内容，则不会强制拉回底部。
- 用户真实的触摸、指针或滚轮滚动会立即取消发送跟随和视口跟随；点击上箭头跳回回答开头也会取消视口跟随，避免有意查看上方内容时被再次拉回底部。
- 公开版 PWA shell 缓存升到 `codex-mobile-shell-v63`，版本仍为 `0.1.9`。已安装到主屏幕的 PWA 需要点页面刷新提示、关闭重开，或等待新的 service worker 激活后，才能拿到本次滚动保持修正。

## 当前更新说明

本节为克隆或接手本仓库的人总结当前集成行为。

### 2026-05-19 `codex_min` 最小合并更新日志

本次更新按“尽量不改 main 既有行为，只保留 codex 分支必要功能”的原则整理，主要面向本地 Mobile Web 运行态、手机登录、通知和分支切换。

- 运行态目录统一到仓库内 `.runtime`：access key、uploads、logs、Web Push 状态、ntfy 配置和 mux endpoint 等默认都落在本项目目录下；`.runtime/` 加入 `.gitignore`，避免把本机状态提交到仓库。
- 新增 `/connect` 扫码登录页：电脑本机打开后生成带 `#key=` fragment 的二维码，手机扫码即可写入访问 key；对外访问地址可通过 `CODEX_MOBILE_PUBLIC_BASE_URL` 手动固定。
- ntfy 通知作为 Web Push 的增量通道保留：不替换原有 Web Push。完成通知使用会话标题、回复摘要和 `Open Mobile Web` 链接；提权/审批通知只显示 reason 和打开链接，不暴露具体命令、工作目录或文件列表。ntfy 不设置 `Click` 动作头，通知不会自动打开 Mobile Web。
- `/open?thread=...` 改为桥接页：优先通过已打开的 Mobile Web 标签页切换目标会话，失败时再在当前页打开，减少手机从通知进入时落到错误页面或重复页面的情况。
- Composer 增加 Git 分支控件：可查看当前工作区分支并执行受限的本地分支切换，仍遵循可见工作区和工作树安全检查。
- 启动/重启脚本只保留最小增强：沿用 `.runtime` 下的本地 runtime 产物，并在配置了本地 ntfy 时做启动探测；手动 Restart 仍只重启 Mobile Web shared chain，不重启 WSL、Codex Desktop 或无关服务。
- 新增仓库级 `AGENTS.md`：要求以后改运行行为必须补/改单元测试，新增功能必须补功能级测试，测试结果经用户确认后再提交。
- 测试覆盖增加：新增 `test/ntfy-notification-format.test.js`，并扩展现有移动端、通知和启动脚本测试，覆盖 `.runtime` 默认路径、扫码登录 fragment、ntfy 标题编码、审批通知脱敏、完成通知格式、`/open` 桥接页和 ntfy 手机订阅文档。

本次刻意不纳入：本地 HTTPS 旧方案、共享 mux 大改、WebSocket 代理诊断脚本，以及相对 main 的删除/替换型改动。

### 桌面端/移动端共享流

- Windows 桌面端实时同步通过 `codex-app-server-mux.js` 和 `start-codex-desktop-shared.ps1` 实现。
- 已包含 macOS 脚本并记录实现方式，但桌面端实时同步仍需要在真实 Mac/Codex Desktop 构建上验证。
- 当 Mobile Web 检测到 shared mux endpoint 时，它会在当前进程生命周期内把该 endpoint 视为必需 app-server。如果 shared endpoint 断开，Mobile Web 会报告 shared-stream 错误，而不是静默启动独立 app-server。
- 即使 Mobile Web 启动时还没有 mux endpoint，`-RequireSharedAppServer` / `CODEX_MOBILE_REQUIRE_SHARED_APP_SERVER=1` 也会强制执行同一规则。
- `CODEX_MUX_KEEP_ALIVE=1` 会在 Codex Desktop 退出后保持 mux 和真实 app-server 存活，使 Mobile Web 能继续使用同一个 live stream。
- 再次通过 shared launcher 启动 Desktop 时，会连接到已有 mux endpoint，而不是创建第二个 app-server。

### Mux 重放与重连

- mux 为最近的 app-server notification 保留有界 replay buffer：
  - `turn/*`
  - `item/*`
  - `thread/*`
  - `account/rateLimits/updated`
- 在 `initialize` 时，Mobile Web 会收到未解决的 server request 和已缓冲 notification，因此手机浏览器重连或刷新后可在 replay window 内追上状态。
- pending approval/server request 会重放给所有客户端，因为它们可能阻塞活动 turn。
- 现在默认同时为 Mobile Web 和 Desktop 启用历史 notification replay。如果需要为诊断禁用 Desktop replay，请设置 `CODEX_MUX_REPLAY_DESKTOP_NOTIFICATIONS=0`。
- 重放缓冲条目以完整 notification 存储，只在真正发送给移动端客户端时才压缩。这既保留 Desktop 重连 replay 保真度，也保留 Mobile payload 控制。
- TCP 客户端背压视为正常 `drain` 条件。mux 会记录延迟，但不会仅因一次 write 返回 `false` 就断开 Desktop 或 Mobile Web。
- mux replay buffer 出现之前漏掉的事件无法从 mux 内存重建。之后的离线区间由配置的 buffer 大小和保留时间覆盖。

### 审批控制

- Mobile Web 会把 app-server 的审批请求渲染为当前线程中的卡片。
- 支持的 approval 类型包括命令执行、文件变更和权限配置请求。
- 每个 pending 卡片提供：
  - `允许一次`
  - `本会话允许`
  - `拒绝`
- 审批回应会通过同一个 shared app-server stream 返回，避免为了回应权限而创建单独流。
- 当存在 `turnId` 时，approval card 会渲染在关联 turn 内。请求被回应后，大卡片会折叠为单行状态，而不是继续作为完整卡片留在对话底部。

### 消息提交与活动 turn

- 浏览器每次提交消息时都会发送 `clientSubmissionId`。
- 对于会发送 `clientSubmissionId` 的现代客户端，服务端只按该 id 去重。这可避免有意重复发送的短消息（例如 `continue`）被错误地当作重复内容抑制。
- 对于不发送 `clientSubmissionId` 的旧客户端，服务端会回退使用由 thread id、active turn id、cwd、model、effort、消息文本和附件元数据组成的内容指纹。
- 如果同一个 request id 或同一个旧内容指纹在 `CODEX_MOBILE_MESSAGE_DEDUPE_WINDOW_MS` 内重复出现，服务端返回原来的 in-flight/completed 结果，不会再次调用 `turn/start` 或 `turn/steer`。
- 在活动 turn 中，Mobile Web 会提交 active turn id。服务端在可用时使用 app-server `turn/steer`，让 Desktop 和 Mobile 保持在同一个活动流上。
- 活动 turn 的 `turn/steer` 成功后，服务端还会发送一个由 `clientSubmissionId` 标识的确定性 mux-local `mux/userMessage` echo。即使 app-server 接受 steer 请求但没有 replay user-message item，用户的 mid-turn 输入也能在 Mobile Web 中可见。
- 消息提交现在会写入紧凑的服务端 `[message-submit]` 诊断日志，覆盖 received、empty、completed 和 failed 提交。这些日志包含 id 和计数，不包含原始消息文本。
- 浏览器可以提交紧凑的 `[client-event]` 诊断事件，例如 UI 卡顿、发送卡顿、发送按钮未提交和发送失败。这些事件是 best-effort，只用于本地运行诊断。
- 线程刷新合并时，浏览器会保留 `mux-user-*` user-message echo item，因为这些合成可见输入可能不存在于 app-server 返回的持久线程快照中。
- 对于新 turn，Mobile Web 会读取线程最后一个 rollout `turn_context` 和 `state_5.sqlite` 元数据，并在 app-server 协议支持时转发继承的 approval policy、sandbox policy、reasoning summary 和配置的 verbosity。这使 Mobile Web turn 与 Desktop 使用的线程权限保持一致。
- 对于 full-access 线程，Mobile Web 的新 turn 会做规范化：如果继承的 sandbox 是 `danger-full-access`，或权限配置授予根写访问，而持久 approval mode 缺失或仍为 `on-request`，Mobile Web 会发送 `approvalPolicy: "never"`。这符合用户对“完全访问权限”的预期，并避免新 turn 出现冗余命令审批卡片。
- 输入区权限 chip 会在模型/推理后只读显示当前线程/默认权限。Mobile Web 不发送移动端选择的 `permissionMode`；它遵循当前线程 runtime settings 以及服务端解析出的本地 `%USERPROFILE%\.codex\config.toml` 默认值。
- 较旧的 mux-local `mux/userMessage` echo 仍保留为 fallback，用于不支持 `turn/steer` 的 app-server 构建。

### 移动端 UI 稳定性

- 对话渲染使用轻量 keyed DOM patcher，因此状态轮询和无变化刷新不会替换整个对话。
- 实时 reasoning delta 只更新计时器活动标签，不创建可见对话行。
- 移动端前台恢复处理 `visibilitychange`、`pageshow`、`focus`、`orientationchange`、`visualViewport` 变化和窗口 resize。
- 在 iOS 上，从输入法或权限页面返回时可能留下过期/空白的合成视口。应用会维护 JS 驱动的 `--app-height`，并在恢复后运行多次轻量视觉恢复。
- 上传的图片消息渲染为居中缩略图，而不是全宽原始图片或 data URL。
- 非图片上传保存在本地，并在消息文本中以绝对路径引用。

### 移动端会话列表与复制动作

- 主题偏好以 `codexMobileTheme` 存入 `localStorage`，接受值为 `system`、`dark` 和 `light`。早期 inline script 会在 app bundle 加载前应用主题，减少深浅色模式之间的闪烁。
- 字体大小偏好以 `codexMobileFontSize` 存入 `localStorage`，接受值为 `small`、`default`、`large`、`xlarge` 和 `xxlarge`。它与主题选择位于同一个设置面板，而不是单独的侧边栏 header 下拉框，因此显示设置共享一致的移动端控制界面。
- 在 overlay 布局中，可通过菜单按钮或左边缘右滑手势打开 session 列表。打开列表有意保持快速：已有列表数据会立即渲染，只有缓存列表超过 60 秒时，Mobile Web 才会在后台静默刷新。
- 线程行现在支持长按 action sheet。重命名会调用 `PATCH /api/threads/<threadId>/name`，名称最长 120 字符；服务端会尝试多种 app-server 线程标题方法，如果连接的 app-server 不支持重命名，则返回 `501`。
- 长按和滑动处理器会通过禁用 action row 上的选择来避免 iOS 线程卡片文本选择副作用，同时只在可编辑重命名控件中保留文本选择。
- 复制按钮在安全上下文中使用浏览器 Clipboard API；必要时回退到隐藏 textarea 和 `execCommand("copy")`。复制文本只保留在当前渲染周期的内存中，不会持久化。

### 自更新

- 服务器启动时，Mobile Web 会针对 `CODEX_MOBILE_UPDATE_REMOTE` / `CODEX_MOBILE_UPDATE_BRANCH` 调度后台 `git fetch`，默认目标是 `origin/main`。
- 浏览器登录后也会检查更新状态，并在侧边栏版本 pill 中显示。当前 checkout 已是最新或 Git 元数据不可用时，pill 保持被动显示。
- 点击可用更新会先确认，然后只执行 fast-forward 更新。如果当前分支不是配置分支、工作树有本地修改、本地提交领先远端或与远端分叉，更新会拒绝执行。
- fast-forward 成功后，服务器会发送 HTTP 响应并在短暂延迟后退出。常规 Windows 隐藏启动 wrapper 会监督 listener，并从更新后的文件重新启动它。
- `node server.js`、`npm start` 或一次性 shell 命令等手动启动方式没有 supervisor。这类部署会应用更新、退出旧 Node 进程，然后需要操作者手动重新执行同一个服务命令。
- 更新动作只改变被 Git 跟踪的仓库文件。`<repo>/.runtime` 下的运行态数据（例如 `access_key`、uploads、VAPID keys、subscriptions 和 logs）保持未跟踪，不会被覆盖。

中文说明：

- 本公开版把自更新能力放到侧边栏版本位置。登录后会后台检查当前仓库的 `origin/main` 是否有新提交；有可安全更新的提交时，版本 pill 会显示更新提示。
- 点击更新提示后会先弹出确认框。确认后只执行 fast-forward 更新，不会执行 reset、强制覆盖或合并冲突处理。
- 如果本地公开版部署目录有未提交改动、当前分支不是 `main`、本地提交领先远端或与远端分叉，自动更新会拒绝执行并提示原因。这样可以避免覆盖部署者自己的本地修改。
- 更新成功后，Node 服务会在返回响应后退出；Windows 隐藏启动 supervisor 会重新拉起服务。手动启动场景下，如果没有 supervisor，需要用户按原启动命令重新启动。
- 需要自动拉起的部署，应通过 Windows 启动任务、windowless supervisor 或 macOS shared launcher 运行。直接手动运行 `node server.js`、`npm start` 或一次性 shell 命令时，自更新会完成文件更新并停止旧服务，但不会凭空创建新的 Node 进程；这时需要在部署机重新执行启动命令。
- 本次公开版发布把 `package.json` 版本升到 `0.1.1`，高于当前私有工作区的 `0.1.0`，便于用旧公开版克隆测试“发现更新 -> 拉取 -> 重启 -> 版本升高”的完整链路。
- 本次公开版 PWA shell cache 同步升到 `codex-mobile-shell-v12`，安装到主屏幕的浏览器在 service worker 激活后会重新加载新的 HTML、CSS 和 JavaScript 资源。

### 改动后需要哪种重启

拉取更新后按下表处理：

| 改动区域 | 需要执行的动作 |
| --- | --- |
| 仅 `public/index.html`、`public/app.js`、`public/styles.css` | 刷新浏览器标签页。Node server 会从磁盘提供这些文件。 |
| `server.js` | 重启 Mobile Web。 |
| `codex-app-server-mux.js` | 完全退出 Desktop，并用强制重启 mux 选项启动一次。 |
| `start-codex-desktop-shared.ps1` 或 shim 文件 | 完全退出 Desktop，然后通过更新后的 shared launcher 重新启动。 |
| Windows 启动脚本 | 重新运行 `install-codex-mobile-web-startup.ps1`，让计划任务指向当前 launcher。 |
| macOS `.sh` launcher 文件 | 重新运行 `npm run check:macos`，然后通过更新后的脚本重新启动。 |

Windows mux 替换：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start-codex-desktop-shared.ps1 -ForceRestartMux
```

Windows 上重启 Mobile Web：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start-codex-mobile-web.ps1 -HostAddress 0.0.0.0 -Port 8787 -RequireSharedAppServer
```

## app-server 桥接设计

Desktop live 同步依赖让 Codex Desktop 和 Mobile Web 连接到同一个 `codex app-server` 进程。

bridge 由 `codex-app-server-mux.js` 实现：

1. Codex Desktop 启动时使用 app-server 命令覆盖。
2. 该覆盖命令启动 mux 进程，而不是直接启动 `codex app-server`。
3. mux 通过 stdio 以子进程方式启动真实 `codex app-server`。
4. Codex Desktop 通过 stdio 保持连接到 mux。
5. mux 还为 Mobile Web 打开一个 loopback JSONL TCP server。
6. mux 在 Codex 状态目录下写入 endpoint 文件：

```text
<repo>/.runtime/app-server-mux/endpoint.json
```

7. Mobile Web 检测该 endpoint 文件，并连接到同一个 mux-backed app-server stream。

mux 必须保持 stdout 干净，因为 stdout 是 Desktop app-server 协议通道。诊断信息会写入 mux 日志文件。

当 `CODEX_MUX_KEEP_ALIVE=1` 时，Desktop stdio 客户端断开后，mux 会保持真实 app-server 和 TCP endpoint 存活。之后通过同一 wrapper 启动 Desktop 时，会重新连接到已有 mux，而不是启动第二个 app-server。

mux 还代理命令、文件变更和权限审批等 app-server request。这使 Mobile Web 能显示 approval card，并回应 `允许一次`、`本会话允许` 或 `拒绝`，无需创建单独 app-server stream。

mux 保留有界 notification replay buffer。Mobile Web 重连后会收到缓冲的 `turn/*`、`item/*`、`thread/*` 和 rate-limit notification；Desktop notification replay 默认关闭，以避免回滚 Desktop 已加载的持久线程视图。未解决的 approval/server request 会同时重放给 Desktop 和 Mobile Web。

## Windows 桌面端实时同步

状态：已实现并验证。

Codex Desktop 通常会通过 stdio 启动自己的 `codex app-server`。如果 Mobile Web 启动单独 app-server，两个客户端都能读取持久 `.codex` 状态，但 live UI stream 不会完全收敛。

在 Windows 上进行 live 同步时，请使用可选 mux launcher：

1. 完全退出 Codex Desktop。
2. 通过 shared launcher 启动 Desktop：

```powershell
cd C:\path\to\codex-mobile-web
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start-codex-desktop-shared.ps1
```

如果 Codex Desktop 需要通过本机代理访问网络，但不希望长期污染用户级环境变量，可以使用代理 wrapper 启动：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start-codex-desktop-shared-proxy.ps1 -NoMuxKeepAlive
```

代理地址优先来自参数 `-ProxyUrl`，其次来自 `CODEX_MOBILE_PROXY_URL`，最后来自 `<repo>\.runtime\local-config.json`：

```json
{
  "proxyUrl": "http://127.0.0.1:10809",
  "proxyTestUrl": "https://api.openai.com/v1/models",
  "setAllProxy": false
}
```

wrapper 会先用该代理测试 `proxyTestUrl`；代理不可用时会在控制台等待。测试通过后，它会临时写入用户级 `HTTP_PROXY`、`HTTPS_PROXY` 和 `NO_PROXY`，随后启动隐藏 worker 并由 worker 启动 Desktop，避免 Codex/mux 输出接到当前控制台。worker 会等待 mux endpoint 就绪或默认 60 秒超时，然后只删除本次写入且仍匹配的代理变量，例如 `reg delete HKCU\Environment /v HTTP_PROXY /f`。默认不设置 `ALL_PROXY`；只有传入 `-SetAllProxy`、设置 `CODEX_MOBILE_SET_ALL_PROXY=1` 或配置 `"setAllProxy": true` 时才设置。ntfy 发布逻辑使用直连 HTTP(S) 请求，并且 wrapper 会把本地地址和 ntfy host 加入 `NO_PROXY`。

如果不使用计划任务，也可以让代理 wrapper 在 shared mux 就绪后直接启动 Mobile Web listener：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start-codex-desktop-shared-proxy.ps1 -NoMuxKeepAlive -ForceRestartMux -ProxyUrl "http://127.0.0.1:10809" -StartMobileWeb
```

`-StartMobileWeb` 会让隐藏 worker 在 mux endpoint 就绪后调用 `start-codex-mobile-web.ps1 -RequireSharedAppServer`，不会启动 standalone mux。

3. 启动或重连 Mobile Web。

launcher 只为它启动的 Desktop 进程设置 `CODEX_CLI_PATH`。必要时，它会从 `codex-app-server-mux-shim.cs` 构建 `<repo>\.runtime\codex-app-server-mux.exe`，因为 Windows Codex Desktop 期望 `CODEX_CLI_PATH` 指向真实 `.exe`。

如果 `<repo>\.runtime\notify.json` 或匹配的 `CODEX_MOBILE_NTFY_*` 环境变量指向本地 ntfy server，Desktop shared launcher 也会查找 `<repo>\.runtime\ntfy\start-ntfy-server.ps1`，并在启动 Desktop 前运行它。传入 `-SkipNtfy` 可跳过这个本地 ntfy 启动探测。

默认情况下，launcher 会设置 `CODEX_MUX_KEEP_ALIVE=1`。即使 Desktop 完全退出，mux 和真实 app-server 也应继续存活，使 Mobile Web 能继续使用同一个 stream。再次通过 launcher 启动 Desktop 时，新的 Desktop stdio 会话会连接到已有 mux。

因为 keep-alive 会有意保留 mux 进程，普通 Desktop 重启不会重新加载修改后的 mux 代码。更新 bridge 代码后，请完全退出 Desktop，并用以下方式启动一次：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start-codex-desktop-shared.ps1 -ForceRestartMux
```

这会在启动 Desktop 前停止 endpoint 文件中记录的 mux PID，因此下一次 Desktop 会话会从当前文件创建新的 mux。

mux 会在这里写入 endpoint 文件：

```text
<repo>\.runtime\app-server-mux\endpoint.json
```

Mobile Web 会自动检测该 endpoint。如果 Mobile Web 在 mux 可用前已经运行，请重启 Mobile Web 或调用：

```text
POST /api/app-server/reconnect
```

如需严格 shared-stream 运行，请禁用 managed fallback 启动 Mobile Web：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start-codex-mobile-web.ps1 -HostAddress 0.0.0.0 -Port 8787 -RequireSharedAppServer
```

在此模式下，如果 shared mux endpoint 不可用，Mobile Web 会报告错误，而不是启动单独 app-server 并创建分叉 stream。

## macOS 桌面端实时同步

状态：已包含 launcher 脚本，但完整 Desktop live-sync 仍需要在真实 Mac/Codex Desktop 构建上通过验证。

Standalone Mobile Web 可以在 macOS 上运行。bridge 核心 `codex-app-server-mux.js` 是 Node.js，可跨平台。macOS launcher 使用 `CODEX_CLI_PATH` 让 Codex Desktop 启动 `codex-app-server-mux-macos.sh`，该脚本再 exec Node mux，且不会向 app-server 协议 stdout 写入内容。

当前限制：

- `start-codex-desktop-shared.ps1` 是 Windows 专用脚本。
- `codex-app-server-mux-shim.cs` 构建 Windows `.exe`。
- macOS shell-wrapper 启动已实现，但在下方 checklist 通过前应视为未验证。
- 如果未来 Codex Desktop 构建拒绝把 shell script 作为 `CODEX_CLI_PATH`，请增加一个极小的原生 macOS executable shim，用于 exec 同一个 mux 命令。

### macOS 桥接启动

最简单方式是使用单命令 launcher。它会退出并通过 mux 重新启动 Codex Desktop，在后台启动 Mobile Web，并从 `8789` 到 `8899` 中选择第一个空闲且未保留端口。`8797` 默认保留，因此当其他本地 Agent Web 服务使用该端口时不会被自动选中：

```bash
cd /path/to/codex-mobile-web
./start-codex-shared-mobile-macos.sh
```

脚本会打印本地 URL、手机 URL、access key 文件和日志路径。要强制指定端口：

```bash
./start-codex-shared-mobile-macos.sh --port 8789
```

调整保留端口列表：

```bash
CODEX_MOBILE_RESERVED_PORTS=8797,8787 ./start-codex-shared-mobile-macos.sh
./start-codex-shared-mobile-macos.sh --reserved-ports 8797,8787
```

如果你确实希望自动模式考虑范围内所有端口，请禁用保留列表：

```bash
./start-codex-shared-mobile-macos.sh --no-reserved-ports
```

下面的手动步骤适用于诊断 Desktop bridge。

1. 完全退出 Codex Desktop。
2. 验证 launcher 环境：

```bash
cd /path/to/codex-mobile-web
npm run check
npm run check:macos
./start-codex-desktop-shared-macos.sh --print-only
```

3. 通过 shared launcher 启动 Codex Desktop：

```bash
./start-codex-desktop-shared-macos.sh
```

如果 Codex 仍在运行，launcher 会退出，而不是连接到错误进程。可以要求它先退出 Codex：

```bash
./start-codex-desktop-shared-macos.sh --force-quit
```

4. 在另一个终端启动 Mobile Web：

```bash
./start-codex-mobile-web-macos.sh --host 0.0.0.0 --port 8787
```

常用 launcher 覆盖参数：

- `--app /Applications/Codex.app`
- `--desktop-exe /Applications/Codex.app/Contents/MacOS/Codex`
- `--codex "$(command -v codex)"`
- `--node "$(command -v node)"`
- `--codex-home "$HOME/.codex"`
- `--mux-wrapper "$PWD/codex-app-server-mux-macos.sh"`

launcher 会设置：

- `CODEX_HOME`
- `CODEX_CLI_PATH`
- `CODEX_MUX_SCRIPT_PATH`
- `CODEX_MUX_CODEX_EXE`
- `CODEX_MUX_NODE_EXE`
- `CODEX_MUX_KEEP_ALIVE=1`

它会直接启动 `/Applications/Codex.app/Contents/MacOS/Codex`，使环境变量得以继承。

### macOS 桥接验证清单

通过 shared launcher 启动 Desktop 后：

1. 确认 mux endpoint 文件存在：

```bash
cat ./.runtime/app-server-mux/endpoint.json
```

预期形态：

```json
{
  "protocol": "jsonl-tcp",
  "host": "127.0.0.1",
  "port": 12345,
  "pid": 111,
  "childPid": 222,
  "capabilities": {
    "mobileUserMessageEcho": true,
    "serverRequestProxy": true,
    "notificationReplay": true
  }
}
```

2. 确认 mux 日志存在，且没有 fatal 启动错误：

```bash
tail -100 ./.runtime/app-server-mux/mux.log
```

3. 启动 Mobile Web：

```bash
cd /path/to/codex-mobile-web
export CODEX_HOME="$HOME/.codex"
export CODEX_MOBILE_HOST="0.0.0.0"
export CODEX_MOBILE_PORT="8787"
export CODEX_MOBILE_REQUIRE_SHARED_APP_SERVER=1
npm start
```

4. 通过已认证 UI 打开 `/api/status`，确认 transport 是 `external-jsonl-tcp`。

5. 从 Desktop 启动一个测试 turn，观察 Mobile Web 是否收到 live update。

6. 从 Mobile Web 发送 mid-turn 消息，确认 Desktop 在同一个活动 turn 中显示用户消息和后续 Codex 输出。

7. 退出 Desktop，确认 `CODEX_MUX_KEEP_ALIVE=1` 时 mux/app-server 仍保持存活。

8. 通过 wrapper 重新启动 Desktop，确认它连接到已有 mux endpoint，而不是启动第二个 app-server。

在此清单通过真实 Mac 验证前，应把 macOS Desktop live 同步视为未验证。

### macOS 上的独立 mux

Mac 用户仍可尝试仅供 Mobile Web 使用的 standalone mux 模式：

```bash
cd /path/to/codex-mobile-web
export CODEX_HOME="$HOME/.codex"
export CODEX_MUX_STANDALONE=1
node codex-app-server-mux.js
```

然后在另一个终端启动 Mobile Web：

```bash
cd /path/to/codex-mobile-web
export CODEX_HOME="$HOME/.codex"
export CODEX_MOBILE_HOST="0.0.0.0"
export CODEX_MOBILE_PORT="8787"
npm start
```

这样可以让 Mobile Web 连接到 mux endpoint，但它本身不会让 Codex Desktop 共享该 mux。

## Web Push 通知

Web Push 是可选功能，用于在 Codex turn 完成时向手机发送通知。

本项目不提供共享 push gateway、托管 HTTPS endpoint 或提交到仓库的证书。每个用户都在自己的机器上运行 Mobile Web，通过 HTTPS 暴露本地服务器，并让服务器生成自己的本地 VAPID key pair。

要求：

- 通过 HTTPS 打开 Mobile Web。iOS Safari/PWA push 不支持普通 LAN HTTP。
- 在 iOS 上，先把 HTTPS Mobile Web 页面添加到主屏幕，并从主屏幕图标打开，然后再启用通知。
- iOS 弹出通知权限提示时选择允许。
- Web Push 运行态文件保留在 `<repo>/.runtime` 下，不要提交。
- 标准 Web Push 不需要 Apple Developer 账号。Apple Push 会通过浏览器的 Web Push subscription endpoint 联系。
- 不需要公共 HTTP 注册步骤。唯一面向公网的要求是手机从有效 HTTPS origin 打开 Mobile Web。

当前 Windows/Tailscale 示例：

```powershell
tailscale serve --https=8443 http://127.0.0.1:8787
```

然后打开：

```text
https://<tailscale-host>.ts.net:8443/
```

登录后，在 Mobile Web 菜单/顶部控件中使用 `Enable notifications` 按钮。创建 subscription 后，同一按钮会变为 `Send test notification`。

通知行为：

- 测试通知标题：`Codex Mobile Web`。
- turn 完成通知标题：`<thread-title>`。
- turn 完成通知正文：`This turn 已结束 · <local time>`。
- turn 完成通知会按 turn id 绑定 `turn/started` 元数据，然后在 `turn/completed` 时复用该线程 id 和标题。这可避免一个 shared-thread stream 的完成通知被标成另一个线程的标题。
- turn 完成 Web Push 和普通线程列表会跳过记录在 `state_5.sqlite` `thread_spawn_edges` 中的 Sub Agent 子线程，或带有线程 `agent_nickname` / `agent_role` 标记的线程。父/主线程完成仍可通知，但单个 Sub Agent 完成不会创建独立手机通知或普通 session 行。
- 点击通知会在存在 thread id 时打开 Mobile Web 并切换到相关线程。service worker 会向已打开的 Mobile Web 窗口发送 `codex-open-thread` 消息，因此已安装的 iOS/PWA 会话不必依赖完整浏览器导航来切换线程。
- 通知 payload 会带目标线程 ID。如果 Mobile Web 已经打开，service worker 会聚焦现有窗口并把目标线程 ID 发给前端，前端收到后直接保存当前线程并调用线程详情加载接口；如果没有现有窗口，则先打开 `/`，再把目标线程 ID 通过消息传给新窗口。这样点击 Web Push 后应进入对应线程，同时减少移动端 PWA 把 `/?thread=...` 当成另一个启动窗口的机会。
- 任务完成通知的标题直接使用完成任务所在的线程名，正文只显示完成状态和本地时间。服务端会在 `turn/started` 时记录 turn id 对应的线程 id 和标题，在 `turn/completed` 时复用这份绑定，避免一个线程的完成事件被标成另一个线程。

VAPID 详情：

- VAPID keys 会自动生成并存储在 `<repo>/.runtime/web-push-vapid.json`。
- 订阅信息存储在 `<repo>/.runtime/web-push-subscriptions.json`。
- `CODEX_MOBILE_PUSH_SUBJECT` 可覆盖 VAPID subject。
- 不要为 Apple Push 使用 `localhost` VAPID subject。Apple 可能以 `BadJwtToken` 拒绝；默认 subject 是非 localhost 的 contact URI。
- 生成的 VAPID 私钥和浏览器订阅端点属于本地运行态数据。不要提交到公共仓库，不要粘贴到 issue，也不要复制到共享 handoff 文件。

## ntfy 通知

ntfy 是可选增量功能。Web Push 仍然支持；配置 ntfy 只会增加另一条通知路径。

创建 `<repo>/.runtime/notify.json`：

```json
{
  "type": "ntfy",
  "ntfyUrl": "https://ntfy.sh/your-private-topic"
}
```

也可以拆分 endpoint：

```json
{
  "type": "ntfy",
  "ntfyServer": "https://ntfy.sh",
  "ntfyTopic": "your-private-topic"
}
```

在手机上订阅：

1. 在手机上安装 ntfy app，并允许通知权限。
2. 订阅 Mobile Web 使用的同一个 topic。
3. 如果 Mobile Web 发布到本地 ntfy server，手机上不要使用 `127.0.0.1`。请使用电脑 LAN 地址和同一个 topic 名称。

例如，电脑端配置发布到本地：

```json
{
  "type": "ntfy",
  "ntfyUrl": "http://127.0.0.1:2586/<topic>"
}
```

手机应订阅：

```text
Server: http://<computer-lan-ip>:2586
Topic: <topic>
```

或在手机上打开这个 topic URL：

```text
http://<computer-lan-ip>:2586/<topic>
```

使用 `https://ntfy.sh/your-private-topic` 时，请订阅 server `https://ntfy.sh` 和 topic `your-private-topic`。

当已跟踪的主线程 turn 完成，或 Codex 需要可操作的审批/输入回应时，Mobile Web 会发送 ntfy 通知，包括命令、文件变更和权限审批请求。审批通知正文只显示请求 reason 和打开链接，不显示具体命令。ntfy 通知不会设置 `Click` action header；请从通知正文中的链接手动打开 Mobile Web。如果希望这些正文链接使用固定的手机可访问 Mobile Web URL，请设置 `CODEX_MOBILE_PUBLIC_BASE_URL`。

## 常用环境变量

| 变量 | 用途 |
| --- | --- |
| `CODEX_HOME` | Codex 状态目录。在 `server.js` 和 `codex-app-server-mux.js` 中默认是用户 home 下的 `.codex`。 |
| `CODEX_MOBILE_RUNTIME_DIR` | Mobile Web 运行态目录，用于 access key、uploads、logs、Web Push 状态、npm cache、mux endpoint 文件和其他本地文件。默认 `<repo>/.runtime`。 |
| `CODEX_MOBILE_HOST` | Web server 绑定 host。手机访问请使用 `0.0.0.0`。 |
| `CODEX_MOBILE_PORT` | Web server 端口，默认 `8787`。 |
| `CODEX_MOBILE_PUBLIC_BASE_URL` | 可选 base URL，会编码进 `/connect` 二维码和外部通知正文链接，例如 `http://192.168.1.100:8787`。 |
| `CODEX_MOBILE_RESERVED_PORTS` | `start-codex-shared-mobile-macos.sh` 自动模式跳过的逗号分隔端口，默认 `8797`。当其他本地 Agent Web app 保留固定端口时使用。 |
| `CODEX_MOBILE_CODEX_EXE` | Codex CLI 可执行文件路径/名称。 |
| `CODEX_MOBILE_DISABLE_UPDATE_CHECK` | 设为 `1`、`true`、`yes` 或 `on` 时禁用启动/浏览器 Git 更新检查。 |
| `CODEX_MOBILE_UPDATE_REMOTE` | 自更新检查使用的 Git remote，默认 `origin`。 |
| `CODEX_MOBILE_UPDATE_BRANCH` | 自更新检查使用的 Git branch，默认 `main`。 |
| `CODEX_MOBILE_UPDATE_CHECK_TIMEOUT_MS` | 更新检查 Git 命令超时时间，默认 `15000`。 |
| `CODEX_MOBILE_UPDATE_APPLY_TIMEOUT_MS` | fast-forward 更新命令超时时间，默认 `120000`。 |
| `CODEX_MOBILE_GIT_BRANCH_TIMEOUT_MS` | Composer Git 分支状态和 checkout 命令超时时间，默认 `12000`。 |
| `CODEX_MOBILE_KEY` | 内联 Web access key。 |
| `CODEX_MOBILE_KEY_FILE` | 自定义 access-key 文件路径。 |
| `CODEX_MOBILE_DISABLE_AUTH` | 设为 `1`、`true`、`yes` 或 `on` 时禁用认证。 |
| `CODEX_MOBILE_UPLOAD_DIR` | 上传存储目录。 |
| `CODEX_MOBILE_MAX_UPLOAD_BYTES` | 每条消息最大总上传字节数。 |
| `CODEX_MOBILE_MAX_UPLOAD_FILES` | 每条消息最大文件数。 |
| `CODEX_MOBILE_SQLITE3_EXE` | 用于读取 Codex `state_5.sqlite` 的可选 `sqlite3.exe` 绝对路径。未设置时，Mobile Web 会先检查常见用户本地 Platform Tools / WinGet 安装路径，再回退到 `PATH` 中的 `sqlite3`。 |
| `CODEX_MOBILE_THREAD_TURNS` | Mobile Web 回退使用 `thread/turns/list` 时返回给手机的最近 turn 数量，默认 `12`。 |
| `CODEX_MOBILE_FULL_THREAD_TURNS` | 正常大小会话通过 `thread/read` 完整读取后返回的 turn 数量，默认 `80`，上限 `200`。 |
| `CODEX_MOBILE_ROLLOUT_CONTEXT_BYTES` | 从线程 rollout 尾部读取以恢复继承 turn runtime settings 的字节数，默认 `4194304`。 |
| `CODEX_MOBILE_ROLLOUT_WARNING_BYTES` | UI 警告和续接动作使用的 rollout JSONL 大小阈值，默认 `209715200`（`200MB`）。 |
| `CODEX_MOBILE_THREAD_DETAIL_ROLLOUT_MAX_BYTES` | Mobile Web 跳过昂贵完整 `thread/read` 详情 RPC、优先使用有界 `thread/turns/list` 的 rollout JSONL 大小阈值，默认 `33554432`（`32MB`）。该值有意低于 `200MB` 警告阈值，使大型会话仍能快速打开且不提前显示警告。 |
| `CODEX_MOBILE_CONTINUATION_BOOTSTRAP_CHARS` | rollout 续接 bootstrap 消息最大字符数，默认 `120000`。 |
| `CODEX_MOBILE_CONTINUATION_RECENT_TURNS` | 汇总进续接 bootstrap 的最近源 turn 数量，默认 `12`，上限 `30`。 |
| `CODEX_MOBILE_CONTINUATION_HANDOFF_TIMEOUT_MS` | 创建新线程前，Mobile Web 等待源线程写入 continuation handoff 文件的时长，默认 `240000`。 |
| `CODEX_MOBILE_CONTINUATION_LATE_HANDOFF_TIMEOUT_MS` | 首次 handoff 等待过期但源线程可能仍在写入时的额外后台等待时间，默认 `600000`。 |
| `CODEX_MOBILE_CONTINUATION_REUSE_HANDOFF_MS` | 重试 continuation 时，最近源线程 handoff 文件可复用的时间，默认 `1800000`（`30 minutes`）。 |
| `CODEX_MOBILE_CONTINUATION_HANDOFF_MIN_CHARS` | 接受为完成的源 handoff 文件最小长度，默认 `400`。 |
| `CODEX_MOBILE_CONTINUATION_HANDOFF_TURN_COMPLETION_TIMEOUT_MS` | handoff 文件写出后，等待源 handoff turn 报告 completed 状态的额外时间，默认 `60000`。 |
| `CODEX_MOBILE_CONTINUATION_JOB_TTL_MS` | 已完成 continuation job 在移动端 UI 中可查询的保留时长，默认 `1800000`（`30 minutes`）。 |
| `CODEX_MOBILE_CONTINUATION_JOB_MAX` | 内存中保留的最大 continuation job 数量，默认 `50`。 |
| `CODEX_MOBILE_CONTINUATION_LINEAGE_MAX_DEPTH` | 新 bootstrap 中包含的最大历史 continuation 链接深度，默认 `2`，上限 `5`。 |
| `CODEX_MOBILE_CONTINUATION_LINEAGE_MAX_CHARS` | bootstrap 中 lineage 指令和 handoff 摘录可使用的最大字符数，默认 `30000`。 |
| `CODEX_MOBILE_MESSAGE_DEDUPE_WINDOW_MS` | 把重复消息提交视为同一请求的时间窗口，默认 `90000`。带 `clientSubmissionId` 的请求按 id 去重；没有该 id 的旧请求回退到内容指纹。 |
| `CODEX_MOBILE_MESSAGE_DEDUPE_MAX` | dedupe cache 中保留的最近消息提交最大数量，默认 `300`。 |
| `CODEX_MOBILE_MUX_REPLAY_NOTIFICATION_LIMIT` | Mobile Web 重连时请求的最大 mux notification 缓冲数量，默认 `200`；未解决的 approval/server request 仍会单独重放。 |
| `CODEX_MOBILE_PUSH_SUBJECT` | Web Push 使用的 VAPID subject。必须是非 localhost contact URI，例如 `mailto:name@example.com` 或 HTTPS URL。 |
| `CODEX_MOBILE_PUSH_TTL_SECONDS` | Web Push TTL 秒数，默认 `3600`。 |
| `CODEX_MOBILE_PUSH_VAPID_FILE` | Web Push VAPID keys 的自定义 runtime 路径。 |
| `CODEX_MOBILE_PUSH_SUBSCRIPTIONS_FILE` | 已保存 Web Push subscriptions 的自定义 runtime 路径。 |
| `CODEX_MOBILE_NOTIFY_CONFIG_FILE` | 自定义 ntfy 配置 JSON 路径。默认 `<repo>/.runtime/notify.json`。 |
| `CODEX_MOBILE_NOTIFY_DISABLED` | 设为 `1`、`true`、`yes` 或 `on` 时禁用 ntfy。 |
| `CODEX_MOBILE_NTFY_URL` | 完整 ntfy topic URL，例如 `https://ntfy.sh/your-private-topic`。 |
| `CODEX_MOBILE_NTFY_SERVER` | 与 `CODEX_MOBILE_NTFY_TOPIC` 配合使用的 ntfy server base URL。 |
| `CODEX_MOBILE_NTFY_TOPIC` | 与 `CODEX_MOBILE_NTFY_SERVER` 配合使用的 ntfy topic。 |
| `CODEX_MOBILE_NTFY_TOKEN` | authenticated ntfy server 使用的 Bearer token。 |
| `CODEX_MOBILE_NTFY_AUTHORIZATION` | authenticated ntfy server 使用的原始 `Authorization` header 值。 |
| `CODEX_MOBILE_NTFY_PRIORITY` | 默认 ntfy priority header。 |
| `CODEX_MOBILE_NTFY_TAGS` | 默认 ntfy tags header。 |
| `CODEX_MOBILE_MUX_ENDPOINT_FILE` | 自定义 mux endpoint 文件路径。 |
| `CODEX_MOBILE_APP_SERVER_WS` | 外部 app-server WebSocket endpoint。 |
| `CODEX_MOBILE_APP_SERVER_TCP` | 外部 app-server JSONL TCP endpoint。 |
| `CODEX_MOBILE_REQUIRE_SHARED_APP_SERVER` | 设为 `1` 时，Mobile Web 必须连接外部/shared app-server endpoint，不能回退到 managed child。 |
| `CODEX_CLI_PATH` | Desktop 侧覆盖值，用于让 Codex Desktop 启动 mux，而不是正常 Codex CLI/app-server 命令。Windows 路径必须是真实 `.exe`；macOS 行为未验证。 |
| `CODEX_MUX_SCRIPT_PATH` | shim/wrapper launcher 使用的 `codex-app-server-mux.js` 路径。 |
| `CODEX_MUX_CODEX_EXE` | mux 用于启动真实 app-server 的真实 Codex CLI 可执行文件。 |
| `CODEX_MUX_NODE_EXE` | shim/wrapper launcher 可选显式 Node 可执行文件。 |
| `CODEX_MUX_STANDALONE` | 设为 `1` 时，不附加 stdin/stdout Desktop client 而启动 mux，适合只测试 Mobile Web mux。 |
| `CODEX_MUX_KEEP_ALIVE` | Desktop stdio 断开后保持 mux 和真实 app-server 存活；Desktop 重新启动后可重新连接到已有 mux。 |
| `CODEX_MUX_ENDPOINT_FILE` | 自定义 mux endpoint 文件路径。 |
| `CODEX_MUX_CODEX_ARGS` | 覆盖真实 Codex app-server 参数。未设置时透传 Desktop 提供的参数，否则 mux 回退到 `app-server --analytics-default-enabled`。 |
| `CODEX_MUX_REPLAY_BUFFER_LIMIT` | Mobile Web 重连 replay 的最大 app-server notification 缓冲数量，默认 `1200`。 |
| `CODEX_MUX_REPLAY_BUFFER_MAX_AGE_MS` | replay buffer 最大保留时间（毫秒），默认 `1800000`（30 分钟）。 |
| `CODEX_MUX_REPLAY_DESKTOP_NOTIFICATIONS` | 控制 Desktop 历史 notification replay。默认启用（`1`）；设为 `0` 可在重连诊断时禁用 Desktop replay。 |

`start-codex-desktop-shared.ps1 -ForceRestartMux` 是 launcher 选项，不是环境变量。它用于 bridge 更新场景，此时需要替换已有 keep-alive mux。

## 排障

### Mobile Web 显示 `Loading thread`

1. 确认 Web server 可访问。
2. 确认 `/api/status` 报告 `ready=true`。
3. 如果启用了严格 shared-stream 模式，检查 mux endpoint 文件是否存在：

```text
<repo>\.runtime\app-server-mux\endpoint.json
```

4. 如果代码变更后 endpoint 指向旧 mux，请完全退出 Desktop 并使用 `-ForceRestartMux`。
5. 如果前端更新后只有一个浏览器标签页过期，刷新该标签页即可。静态文件从磁盘读取，不需要重启 Node。

### Desktop 看不到 Mobile Web 消息

- Desktop 必须通过 shared launcher 启动。普通 Desktop 启动会启动自己的 stdio app-server，不会共享同一个 live stream。
- Mobile Web 状态应显示外部/shared transport，例如 `external-jsonl-tcp`。
- 如果 Desktop 离线而 Mobile Web 继续运行，之后的重连 replay 取决于 mux replay buffer。早于 `CODEX_MUX_REPLAY_BUFFER_MAX_AGE_MS` 或超出 `CODEX_MUX_REPLAY_BUFFER_LIMIT` 的事件可能无法从 mux 内存 replay。
- 如果 Desktop 加载完整历史后视觉上回退，可临时设置 `CODEX_MUX_REPLAY_DESKTOP_NOTIFICATIONS=0`，对比禁用 Desktop replay 后的行为。

### 审批卡片不出现

- 审批卡片需要 shared mux 路径，因为 approval 是 app-server stream 上的 server request。
- 确认 endpoint capabilities 包含 `serverRequestProxy: true`。
- 如果 Mobile Web 连接的是 managed child app-server 而不是 mux，Desktop stream 的 approval 不会出现在 Mobile Web 中。

### iOS 返回空白或黑屏页面

- 先刷新页面，确保加载了最新前端文件。
- 当前公开版构建保留全屏 Home Screen `standalone` 模式，因为这是预期移动端体验。manifest 包含稳定 app id 和 launch-handler hints，但 iOS/WebKit 在某些系统返回路径中仍可能创建独立 PWA scene。
- 不显示入口恢复 overlay。如果 iOS 创建了单独黑屏 PWA scene，请切回原本可用的 scene，或从 app switcher 关闭黑屏 scene；页面不会尝试通过刷新已经正常的原 scene 来 workaround。
- 应用会在 `visibilitychange`、`pageshow` 和 `focus` 后执行多次前台恢复，但 iOS 浏览器合成行为仍可能取决于设备/浏览器版本。
- 如果页面视觉上空白但服务器仍存活，请先切走再切回一次；然后检查完整刷新后问题是否复现。

## 安全说明

- 不要提交 `.codex`、`.runtime`、access keys、上传文件、日志或本地二进制文件。
- 除非已启用认证且确实需要暴露网络访问，否则不要在不可信网络上绑定 `0.0.0.0`。
- 不要把该服务器直接暴露到公网。
- 不要 patch 系统 Codex Desktop 安装。请使用可逆 launcher 或环境变量。
- 上传文件应视为本地运行态数据；非图片上传会通过绝对本地路径引用。

## 给在本仓库工作的 Codex Agent

用户要求你在克隆后操作本仓库时：

1. 先阅读 `README.md`。
2. 在 macOS/Linux 上用 `uname -a` 检查平台；在 Windows 上用 `$PSVersionTable` / `Get-ComputerInfo` 检查平台。
3. 检查 Node 和 Codex：

```bash
node --version
codex --version
```

4. 运行：

```bash
npm run check
```

5. 使用上文对应平台命令启动。
6. 如果用户要求 Desktop live sync：
   - Windows 上，完全退出 Codex Desktop 后使用 `start-codex-desktop-shared.ps1`。
   - macOS 上，使用 `start-codex-desktop-shared-macos.sh`，并说明 Desktop bridge 在真实 Mac 上通过 checklist 前仍未验证。

如果正在修改本仓库，请把持久设置事实记录到 `.agent-context/HANDOFF.md`。
