# Codex Mobile Web

Codex Mobile Web is a local web client for reading and controlling Codex sessions from a phone or another browser on the same network. It talks to `codex app-server`, reads local Codex state, and exposes a compact mobile UI with message sending, image/file uploads, model/effort read-only display, quota display, live operation cards, and turn timing.

This repository does not contain Codex credentials, uploaded files, or a bundled Codex binary. Those are local runtime state on each machine.

## Platform Status

| Platform | Standalone Mobile Web | Desktop live sync through mux | Notes |
| --- | --- | --- | --- |
| Windows | Supported | Supported with the included PowerShell launcher | This is the primary tested platform. |
| macOS | Supported for standalone Mobile Web when `codex` CLI is installed | Launcher scripts included; needs real-Mac verification | macOS Desktop bridge behavior depends on Codex Desktop accepting the shell wrapper through `CODEX_CLI_PATH`. |

Standalone Mobile Web means the browser connects to this local server, and the server starts or connects to a Codex app-server. Desktop live sync means Codex Desktop and Mobile Web attach to the same mux-backed app-server so both UIs see the same active turn stream.

## Requirements

- Node.js `>= 22`
- Git
- Codex CLI installed and authenticated on the same machine
- A local Codex state directory, usually:
  - Windows: `%USERPROFILE%\.codex`
  - macOS: `$HOME/.codex`
- Phone/browser on the same LAN, VPN, or Tailscale route when accessing from another device

Check the runtime:

```bash
node --version
codex --version
```

If Codex CLI is not authenticated, authenticate it first using the normal Codex CLI/Desktop flow for that machine.

## Clone And Validate

```bash
git clone https://github.com/pentiumxp/codex-mobile-web-public.git
cd codex-mobile-web-public
npm ci
npm run check
```

`npm ci` installs the small runtime dependency set. `npm run check` syntax-checks the JavaScript files. On macOS, also run:

```bash
npm run check:macos
```

## Windows Standalone Start

From PowerShell:

```powershell
cd C:\path\to\codex-mobile-web
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start-codex-mobile-web.ps1 -HostAddress 0.0.0.0 -Port 8787
```

Open on the Windows machine:

```text
http://127.0.0.1:8787
```

Open from a phone on the same network:

```text
http://<windows-lan-ip>:8787
```

Examples:

```text
http://192.168.1.25:8787
http://100.x.y.z:8787
```

The startup script prefers this local runtime binary when it exists:

```text
<repo>\.runtime\codex.exe
```

If that file does not exist, it falls back to `codex` from `PATH`.

If your system `node.exe` is older than Node.js 22, pass a newer Node explicitly:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start-codex-mobile-web.ps1 -HostAddress 0.0.0.0 -Port 8787 -NodeExe "C:\path\to\node.exe"
```

## Windows Background Startup

To start Codex Mobile Web when the Windows user logs in without showing a console window, install the included Scheduled Task:

```powershell
cd C:\path\to\codex-mobile-web
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\install-codex-mobile-web-startup.ps1 -RunNow
```

If the Windows `PATH` node is older than Node.js 22, install the task with:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\install-codex-mobile-web-startup.ps1 -RunNow -NodeExe "C:\path\to\node.exe"
```

This is the default mode. It registers a task named `Codex Mobile Web` with an `AtLogOn` trigger under the current Windows user. The task runs `wscript.exe start-codex-mobile-web-hidden.vbs`, which starts PowerShell with `-WindowStyle Hidden`, so it does not create a visible console window.

The task starts after that user logs in and stops when that user signs out. A locked Windows session is fine. Because the task runs as the user, Codex tool calls use the same user profile and can access that user's WSL distributions.

If the installer is launched from another account or a SYSTEM/elevated automation context, pass the target identity and profile explicitly:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\install-codex-mobile-web-startup.ps1 -UserId "$env:COMPUTERNAME\$env:USERNAME" -UserProfilePath "$env:USERPROFILE" -RunNow
```

`-InteractiveLogon` is still accepted for older install commands, but it is no longer required because user-logon startup is the default.

If you intentionally need startup before any user logs in or survival after sign-out, install the optional `LocalSystem` task from an elevated PowerShell session:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\install-codex-mobile-web-startup.ps1 -RunAsSystem -RunNow
```

`LocalSystem` does not store your Windows password and also uses the hidden launcher, but it cannot start WSL distributions. Use the default user-logon mode when Codex tool calls need WSL access.

The task still uses your normal Codex data paths by passing the installing user's profile path into the launcher:

```text
USERPROFILE=<your Windows user profile>
CODEX_HOME=<your Windows user profile>\.codex
CODEX_MOBILE_RUNTIME_DIR=<repo>\.runtime
```

The task runs `wscript.exe` against `start-codex-mobile-web-hidden.vbs`, which then starts PowerShell with window style `Hidden` and waits for it. The PowerShell wrapper starts a standalone mux endpoint when shared-stream mode is required, then starts Mobile Web.

```text
wscript.exe start-codex-mobile-web-hidden.vbs
```

By default, the startup task passes `-EnsureStandaloneMux -RequireSharedAppServer`, so Mobile Web connects to a single mux-backed app-server endpoint instead of silently creating a separate managed app-server stream. Codex Desktop can later attach to the existing mux endpoint when it is launched through `start-codex-desktop-shared.ps1`.

If you intentionally want standalone fallback behavior without a required mux endpoint, install with:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\install-codex-mobile-web-startup.ps1 -AllowManagedFallback -RunNow
```

The windowless launcher appends runtime logs to:

```text
<repo>\.runtime\codex-mobile-web.startup.log
```

To remove the Windows login startup task:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\uninstall-codex-mobile-web-startup.ps1
```

## macOS Standalone Start

On macOS, use the included launcher so the `codex` and `node` commands are resolved to real executable paths before the server starts:

```bash
cd /path/to/codex-mobile-web
npm run check
npm run check:macos

./start-codex-mobile-web-macos.sh --host 0.0.0.0 --port 8787
```

The launcher defaults to:

- `CODEX_HOME="$HOME/.codex"`
- `CODEX_MOBILE_HOST="0.0.0.0"`
- `CODEX_MOBILE_PORT="8787"`
- `CODEX_MOBILE_CODEX_EXE="$(command -v codex)"`
- `node` from `command -v node`

If you only want access from the Mac itself, bind to loopback:

```bash
./start-codex-mobile-web-macos.sh --host 127.0.0.1 --port 8787
```

If `8787` is already in use, choose another port:

```bash
./start-codex-mobile-web-macos.sh --host 0.0.0.0 --port 8789
```

Open on the Mac:

```text
http://127.0.0.1:8787
```

Open from a phone on the same network:

```text
http://<mac-lan-ip>:8787
```

Find the Mac LAN IP with:

```bash
ipconfig getifaddr en0
```

If that returns nothing, check Wi-Fi/Ethernet interfaces:

```bash
ifconfig
```

macOS may ask whether Node.js can accept incoming network connections. Allow it if you want phone access on the LAN. If you only use `http://127.0.0.1:8787` on the Mac itself, LAN firewall access is not required.

## Authentication

By default the server requires an access key.

Key source priority:

1. `CODEX_MOBILE_KEY`
2. `CODEX_MOBILE_KEY_FILE`
3. Default runtime key file:
   - Windows/macOS: `<repo>/.runtime/access_key`

If `CODEX_MOBILE_KEY` is not set and the key file does not exist, the server creates a durable random key on first start. The implementation uses 18 random bytes encoded as `base64url`, then writes the result to the key file with restrictive file permissions where the OS supports them.

Typical generated key shape:

```text
H5X8q6z7Kp1xkY4nQm2AbcDe
```

The key is per machine. Do not reuse another person's key and do not commit it to Git.

### Easiest Login Flow

1. Start the server.
2. Open the local connection page on the computer running the server:

```text
http://127.0.0.1:8787/connect
```

3. Scan the QR code with the phone. The QR opens `http://<computer-ip>:8787/#key=...`, so the phone can log in automatically without typing the access key.
4. After a successful login, the browser stores it in localStorage and a one-year cookie, so normal reloads do not ask again.

The `/connect` QR page is only available from the computer running Mobile Web. The QR uses a URL fragment for the key, so the access key is not sent back to the server as part of the page request or written to server logs.

If the machine has multiple network interfaces and the auto-detected phone URL is not the one you want, set `CODEX_MOBILE_CONNECT_URL`, for example:

```powershell
$env:CODEX_MOBILE_CONNECT_URL = "http://192.168.1.25:8787"
```

When EasyTier subnet proxy is enabled for the LAN address, normally leave `CODEX_MOBILE_CONNECT_URL` unset. Mobile Web prefers the current physical LAN address over the EasyTier tunnel address when it builds QR codes and notification links.

```powershell
$env:CODEX_MOBILE_CONNECT_URL = ""
```

For this setup, advertise `<current-lan-ip>/32` from the PC in EasyTier subnet proxy and reconnect the phone-side EasyTier client after changes so the route is refreshed. The phone can then use `https://<current-lan-ip>:8787` both on LAN and through EasyTier. If DHCP later changes the PC address, update the EasyTier subnet proxy entry to the new physical LAN IP and restart Mobile Web/ntfy so generated links refresh.

Manual login is still available:

1. Copy the generated access key from the machine running the server.
2. Open `http://<computer-ip>:8787` on the phone/browser.
3. Paste the key into the login page.

Read the key:

Windows PowerShell:

```powershell
Get-Content ".\.runtime\access_key"
```

Copy the key directly to the Windows clipboard:

```powershell
Get-Content ".\.runtime\access_key" | Set-Clipboard
```

macOS:

```bash
cat ./.runtime/access_key
```

Copy the key directly to the macOS clipboard:

```bash
cat ./.runtime/access_key | pbcopy
```

If the key file does not exist yet, start the server once. It is created during startup.

### Optional Custom Key

For a short demo on a trusted private network, you can choose your own key with `CODEX_MOBILE_KEY`. Use a non-trivial value; do not use a weak shared password on an untrusted network.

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

When `CODEX_MOBILE_KEY` is set, that environment value is used instead of the key file for that server process.

Disable auth only for isolated local testing:

Windows:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start-codex-mobile-web.ps1 -NoAuth
```

macOS:

```bash
CODEX_MOBILE_DISABLE_AUTH=1 npm start
```

Do not expose an unauthenticated server on a public network.

## Uploads

The composer supports images and files.

Default upload directory:

- Windows/macOS: `<repo>/.runtime/uploads`

Environment overrides:

```bash
CODEX_MOBILE_UPLOAD_DIR=/path/to/uploads
CODEX_MOBILE_MAX_UPLOAD_BYTES=67108864
CODEX_MOBILE_MAX_UPLOAD_FILES=12
```

Behavior:

- Images are sent to Codex as `localImage` input items.
- Image messages render as centered thumbnails in the web UI.
- Non-image files are saved locally and referenced in message text by absolute path so Codex can read them through normal file access.
- Uploaded file contents are local runtime state and must not be committed.

## Interface Notes

- Home view shows recent workspaces and recent threads.
- The sidebar menu header includes a compact settings button. The settings panel contains the theme control (`璺熼殢绯荤粺` / `娣辫壊` / `娴呰壊`) and the font-size control (`灏忓瓧` / `鏍囧噯` / `澶у瓧` / `鐗瑰ぇ` / `瓒呭ぇ`) using the same segmented-button style.
- Theme and font-size choices are saved in the browser. Theme updates the page theme color metadata; iOS PWA status-bar color changes may require closing and reopening the installed app. The light theme now uses a slightly warmer page background so the daytime view is less cold gray while cards and controls stay crisp. Font size adjusts conversation text, markdown, code/table content, approval details, and the composer input.
- The sidebar header also shows the app version/update pill. After login, Mobile Web checks the configured GitHub remote in the background. If the remote branch is ahead, the pill becomes an update action; tapping it asks for confirmation, applies only a clean fast-forward update, then exits the Node listener so the existing startup supervisor can restart it from the updated files.
- When a conversation is scrollable and the user is away from the newest messages, a floating down-arrow button appears above the composer. Tapping it jumps directly back to the latest turn; normal rendering still avoids forcing the scroll position while the user is reading older content.
- 涓枃璇存槑锛氶暱瀵硅瘽濡傛灉鍥犱负鎭㈠銆佸垏鎹㈢嚎绋嬫垨鎵嬪姩婊氬姩鍋滃湪鍘嗗彶娑堟伅涓棿锛岄〉闈細鍦ㄨ緭鍏ユ涓婃柟鏄剧ず鈥滃洖鍒板簳閮ㄢ€濇诞鍔ㄦ寜閽€傛寜閽彧鍦ㄥ綋鍓嶇嚎绋嬪凡鍔犺浇銆佸唴瀹瑰彲婊氬姩涓斾笉鍦ㄥ簳閮ㄦ椂鍑虹幇锛涚偣鍑诲悗绔嬪嵆鍥炲埌鏈€鏂?turn銆傜敤鎴烽槄璇诲巻鍙插唴瀹规椂锛屾櫘閫氬埛鏂颁粛涓嶄細寮哄埗鑷姩婊氬埌搴曢儴銆侾WA/鎵嬫満娴忚鍣ㄥ鏋滀粛鏄剧ず鏃х晫闈紝闇€瑕佸埛鏂颁竴娆℃垨绛夊緟鏂扮殑 service worker 缂撳瓨 `codex-mobile-shell-v36` 婵€娲汇€?
- On phones and tablet portrait/touch layouts, the sidebar menu is not persistent: the main conversation fills the viewport, and the menu opens only after the user taps the top-left menu button. Wide desktop layouts keep the persistent sidebar. On coarse-pointer landscape tablets with enough room, Mobile Web uses a two-column layout with a persistent sidebar and full conversation pane.
- On coarse-pointer landscape tablets, the composer uses a viewport-contained two-row compact layout: runtime indicators and quota on the first row, then attach/input/send on the second row. The split layout constrains both sidebar and main pane height so the composer stays inside the visible app surface.
- On mobile/touch layouts, swiping right from the left screen edge opens the session list without waiting for a network refresh. If the existing session list is newer than 60 seconds, Mobile Web reuses it immediately; older lists open first and then refresh quietly in the background.
- Thread lists and thread detail monitor rollout JSONL size. At the default `200MB` threshold, Mobile Web shows a context-size warning and offers a same-workspace continuation action. The warning can be skipped for the current thread size, and will reappear if that thread grows again past the stored size. After user confirmation, the action first asks the source thread to write a thread-specific handoff file, creates a source-named/date-suffixed continuation thread, sends a scoped bootstrap message, then archives the source thread.
- The continuation bootstrap message explicitly carries source thread metadata, rollout size, inherited runtime settings, the source-thread-generated handoff file, bounded continuation lineage, recent visible turn summaries, and current-workspace `.agent-context/PROJECT_CONTEXT.md` / `.agent-context/HANDOFF.md` excerpts. It does not inject fixed private/public GitHub release rules; those appear only if the current workspace context or source-thread handoff says they are relevant.
- Thread list rows support a left-swipe action to reveal `褰掓。` for any visible thread. This is a direct archive shortcut and no longer starts rollout continuation from the swipe row.
- The left-swipe action stays open after a horizontal swipe until the user taps the card, taps the action, opens another row, or refreshes the list. Mobile browsers can emit a synthetic click after touch gestures, so the UI suppresses that same-gesture click to avoid immediately closing the action.
- Long-pressing a session row opens a mobile action sheet with rename and continuation actions. The row disables accidental system text selection during the long press, while rename input fields still allow normal text selection and editing.
- Agent replies include a `澶嶅埗鍏ㄦ枃` action. Markdown code blocks and command/output detail blocks include smaller copy buttons so users can copy structured text without manually selecting content on iOS.

### Rollout 鍘嬬缉缁帴

褰撶嚎绋嬬殑 rollout JSONL 杈惧埌闃堝€兼椂锛岀晫闈㈡寜閽樉绀轰负鈥滃帇缂╃画鎺モ€濄€傞粯璁ゆ彁閱掗槇鍊兼槸 `200MB`锛屽彲鐢?`CODEX_MOBILE_ROLLOUT_WARNING_BYTES` 瑕嗙洊銆傝鎯呴〉鎻愮ず鍙互鐐光€滆烦杩団€濇殏鏃堕殣钘忥紱闅愯棌璁板綍鎸夆€滅嚎绋?id + 褰撳墠 rollout 澶у皬鈥濅繚瀛橈紝鍥犳璇ョ嚎绋嬬户缁闀垮悗浼氬啀娆℃彁绀恒€傜‘璁も€滃帇缂╃画鎺モ€濆悗锛孧obile Web 浼氬厛鍦ㄦ棫绾跨▼涓惎鍔ㄤ竴涓氦鎺ユ暣鐞?turn锛岃姹傛棫绾跨▼鎶婃湰绾跨▼鐪熷疄鐨勪氦鎺ラ噸鐐瑰啓鍏ュ綋鍓嶅伐浣滃尯鐨?`.agent-context/thread-handoffs/<id>.md` 鏂囦欢銆傝鏂囦欢蹇呴』鍙€荤粨婧愮嚎绋嬪拰褰撳墠宸ヤ綔鍖虹浉鍏崇殑鐩爣銆佸凡瀹屾垚浜嬮」銆佹湭瀹屾垚浜嬮」銆佸叧閿枃浠躲€侀獙璇佺粨鏋滃拰椋庨櫓銆?

绾跨▼璇︽儏璇诲彇杩樻湁涓€涓崟鐙殑鎬ц兘闃堝€硷細`CODEX_MOBILE_THREAD_DETAIL_ROLLOUT_MAX_BYTES`锛岄粯璁?`32MB`銆傚綋 rollout 瓒呰繃杩欎釜鍊兼椂锛孧obile Web 涓嶅啀鍏堣蛋鏄傝吹鐨勫畬鏁?`thread/read`锛岃€屾槸浼樺厛浣跨敤鏈夋暟閲忎笂闄愮殑 `thread/turns/list` 璇诲彇鏈€杩?turns銆傝繖涓槇鍊兼晠鎰忎綆浜?`200MB` 鐨勭晫闈㈡彁閱掗槇鍊硷細渚嬪鍑犲崄 MB 鍒颁竴鐧惧 MB 鐨勭嚎绋嬪彲浠ユ洿蹇垏鎹㈣繘鍏ワ紝浣嗕笉浼氭彁鍓嶆樉绀衡€滃帇缂╃画鎺モ€濊鍛娿€傚彧鏈夎揪鍒?`200MB` 鎻愰啋闃堝€煎悗锛岀晫闈㈡墠鎻愮ず鍘嬬缉缁帴銆?

鏃х嚎绋嬪啓鍑轰氦鎺ユ枃浠跺悗锛孧obile Web 浼氬敖閲忕‘璁ゆ棫绾跨▼浜ゆ帴 turn 宸插畬鎴愶紝鐒跺悗鎵嶅垱寤哄悓宸ヤ綔鍖虹殑鏂扮画鎺ョ嚎绋嬶紝骞跺湪棣栨潯 bootstrap 娑堟伅涓甫鍏ユ簮绾跨▼ ID銆佹爣棰樸€佸伐浣滃尯銆乺ollout 璺緞鍜屽ぇ灏忋€佽繍琛屾潈闄愭憳瑕併€佹簮绾跨▼浜ゆ帴鏂囦欢銆佺画鎺?lineage銆佹渶杩戞簮绾跨▼涓婁笅鏂囷紝浠ュ強褰撳墠宸ヤ綔鍖?`.agent-context/PROJECT_CONTEXT.md` / `.agent-context/HANDOFF.md` 鎽樺綍銆俠ootstrap 涓嶅啀鍥哄畾娉ㄥ叆鍏朵粬宸ヤ綔鍖烘垨鏃犲叧绾跨▼鐨勫彂甯?鎻愪氦瑙勫垯锛涘彧鏈夊綋鍓嶅伐浣滃尯涓婁笅鏂囨垨婧愮嚎绋嬩氦鎺ユ枃浠舵槑纭秹鍙婅繖浜涜鍒欐椂锛屾柊绾跨▼鎵嶅簲鍔犺浇瀹冧滑銆傚墠绔笉浼氫负浜嗗彂璧风画鎺ヨ€屽己鍒舵墦寮€婧愮嚎绋嬶紝閬垮厤婧愮嚎绋嬭繃澶ф椂鍏堝崱鍦?thread detail 璇诲彇锛涚画鎺ヤ换鍔′細閫氳繃 job 鐘舵€佹樉绀哄綋鍓嶉樁娈碉紝鎵嬫満椤甸潰鍒锋柊鍚庝篃浼氱敤鏈湴淇濆瓨鐨?job id 灏濊瘯鎭㈠鏌ヨ锛屽畬鎴愬悗鑷姩鍒囧埌鏂扮嚎绋嬨€?

杩欎釜鍔ㄤ綔涓嶄細鍘熷湴鏀瑰啓鎴栬鍓棫 rollout 鏂囦欢锛涘畠閫氳繃鈥滄簮绾跨▼鍐欎氦鎺ユ枃浠?+ 鏂扮画鎺ョ嚎绋?+ 鏃х嚎绋嬪綊妗ｂ€濋檷浣庡悗缁氦浜掗渶瑕佽鍙栫殑鍘嗗彶鏂囦欢浣撶Н銆傛棫绾跨▼鍦ㄤ氦鎺ユ枃浠剁敓鎴愪笖缁帴绾跨▼鍚姩鎴愬姛鍚庢墠浼氬綊妗ｏ紝浠嶅彲浠庡綊妗ｈ褰曚腑鎵惧洖銆傞鏉?bootstrap 浼氳姹傛柊绾跨▼鍏堣鍙栨簮绾跨▼浜ゆ帴鏂囦欢锛屽啀璇诲彇宸ヤ綔鍖烘寔涔呬笂涓嬫枃锛屽苟鏄惧紡閬垮厤纭涓庡綋鍓嶅伐浣滃尯鏃犲叧鐨勫彂甯冩垨鎻愪氦瑙勫垯銆傜画鎺ユ垚鍔熷悗锛屾湇鍔＄杩樹細鎶?`newThreadId -> sourceThreadId -> handoffFile` 杩藉姞鍒?`.agent-context/thread-handoffs/index.jsonl`锛涗笅涓€娆＄户缁帇缂╂椂锛宐ootstrap 浼氬甫鍏ユ渶澶氬嚑灞?lineage 鎽樿锛屽苟鏄庣‘瑕佹眰 Agent 鍦ㄥ巻鍙蹭簨瀹炪€侀闄┿€佹湭瀹屾垚浜嬮」鎴栨灦鏋勫垽鏂笉纭畾鏃跺厛璇诲彇 lineage 鎸囧悜鐨?handoff 鏂囦欢锛岃€屼笉鏄嚟褰撳墠涓婁笅鏂囩寽銆?

浜ゆ帴鏂囦欢鍜?lineage index 閮藉睘浜庢湰鍦拌繍琛屾€佽祫鏂欍€傚垱寤轰氦鎺ョ洰褰曟椂锛屾湇鍔＄浼氬湪 `.agent-context/thread-handoffs/.gitignore` 鍐欏叆蹇界暐瑙勫垯锛岄槻姝㈣繖浜涜嚜鍔ㄧ敓鎴愮殑 Markdown/JSONL 璧勬枡琚鎻愪氦銆?

绾跨▼鍒楄〃涓殑浠绘剰绾跨▼閮藉彲浠ュ悜宸︽粦鍔ㄩ湶鍑?`褰掓。` 鎸夐挳锛岀敤浜庣洿鎺ュ綊妗ｄ笉鍐嶉渶瑕佹樉绀虹殑浼氳瘽銆傝繖涓姩浣滀細鍏堝脊鍑虹‘璁ゆ彁绀猴紝纭鍚庤皟鐢?`/api/threads/<threadId>/archive`锛屾垚鍔熷悗鍒锋柊鍒楄〃锛涘鏋滃綊妗ｇ殑鏄綋鍓嶆墦寮€绾跨▼锛屽墠绔細娓呯┖褰撳墠璇︽儏瑙嗗浘骞跺洖鍒版湭閫変腑鐘舵€併€備富鍔ㄥ帇缂╃画鎺ヤ笉鍐嶆斁鍦ㄧ嚎绋嬭宸︽粦鍔ㄤ綔閲岋紝浠嶄繚鐣欏湪瓒呴槇鍊艰鎯呮彁绀哄拰闀挎寜鑿滃崟鍔ㄤ綔涓€?

宸︽粦灞曞紑鍚庯紝`褰掓。` 鎸夐挳浼氫繚鎸佸彲瑙侊紝鐩村埌鐢ㄦ埛鐐瑰嚮璇ユ寜閽€佺偣鍑荤嚎绋嬪崱鐗囨敹璧枫€佹墦寮€鍙︿竴琛岋紝鎴栬€呭埛鏂扮嚎绋嬪垪琛ㄣ€傜Щ鍔ㄦ祻瑙堝櫒鍦ㄨЕ鎽告粦鍔ㄥ悗鍙兘琛ュ彂涓€娆″悎鎴愮偣鍑伙紝鍓嶇浼氬悶鎺夎繖娆″悓鎵嬪娍鐐瑰嚮锛岄伩鍏嶆寜閽垰闇插嚭灏辫绔嬪嵆鏀惰捣銆?

iOS/PWA 鐨勬í婊戞墜鍔夸娇鐢?Touch Events 璺緞澶勭悊锛涘鏋滅郴缁熷湪妯粦杩囩▼涓彂鍑?`touchcancel` / `pointercancel`锛屽墠绔細鏍规嵁鏈€鍚庝竴娆℃í鍚戜綅绉诲畬鎴愬睍寮€鍒ゅ畾锛岃€屼笉鏄洿鎺ユ敹璧锋寜閽€?

- The top-right timer shows current turn elapsed time as `鏈疆 HH:MM:SS`.
- The timer is red while a turn is active and muted after completion.
- During an active turn, the timer may append a compact activity label such as `鎬濊€僠, `杈撳嚭`, `鍛戒护`, `鏂囦欢`, `宸ュ叿`, `鎼滅储`, `鍚屾`, or `绛夊緟鎵瑰噯`.
- The timer uses a fixed elapsed-time segment, so activity label length changes do not move the `鏈疆 HH:MM:SS` text.
- After the latest turn finishes, the timer switches to muted styling and shows `宸茬粨鏉焋 instead of any in-progress activity label.
- Live reasoning is not rendered as conversation rows.
- Command/file/tool activity appears as compact operation cards.
- Consecutive command/file operation updates show only the latest operation card unless normal visible content appears between two operations.
- The composer shows model, reasoning effort, permission, and quota as four compact runtime cards.
- Model, reasoning effort, and permission can be changed before sending. Existing-thread sends submit the selected values with the next `turn/start`; new-thread first messages submit the selected values when creating and starting the first turn.
- The composer shows 5-hour and weekly quota as separate reset-aware chips when app-server sends rate-limit updates. Rate-limit updates are cached by model key, and mobile quota display follows the currently selected composer model.
- The send button follows Codex Desktop behavior: empty composer during an active turn shows `Stop`; typed text or attachments switch it back to `Send`.
- When message submission is slow or fails, the UI shows an explicit sending/failed state, keeps the text and attachments available for retry, and logs a compact client event to `/api/client-events` for diagnostics. Quota/rate-limit failures are normalized into a model-specific "棰濆害涓嶈冻锛岃鍒囨崲妯″瀷鍚庨噸璇? message when the backend error text indicates an exhausted limit.
- Composer drafts are saved in the browser per thread and per new-thread workspace. Text uses `localStorage`, attachments use IndexedDB when available, and the submitted draft is cleared only after a successful send.
- The send button has a guarded click path and a short watchdog. If a tap does not submit or a request stalls, Mobile Web reports the condition without forcing a full session reload, reducing the "鍋囨" feeling during network or app-server delays.
- When a thread transitions from running to completed, Mobile Web shows an in-page completion toast in the open browser session. It can also play a short local completion tone or haptic notification. ntfy is the external/background notification path.
- The message input uses a `contenteditable` textbox instead of a native `textarea` to reduce the extra iOS browser input accessory toolbar. Enter sends; Shift+Enter inserts a newline.
- The web app avoids programmatic composer focus after send, thread switch, refresh, and mobile foreground recovery. Mobile keyboards should open only after the user explicitly taps the message input.

### 2026-05-10 Public 鍙戝竷璇存槑

鏈 public 鍙戝竷鍚屾浜嗘渶杩戜竴鎵圭Щ鍔ㄧ浣撻獙鍜?PWA 绋冲畾鎬т慨姝ｏ紝閲嶇偣鏄鍏紑浠撳簱閮ㄧ讲鑰呭湪閲嶆柊瀹夎 PWA銆佸惎鐢ㄦ帹閫佸拰娴呰壊涓婚浣跨敤鏃惰幏寰椾笌褰撳墠绉佹湁楠岃瘉鐗堟湰涓€鑷寸殑琛屼负銆?

- PWA 瀹夎浠嶄繚鎸佸叏灞?`standalone` 妯″紡锛屽苟鍦?manifest 涓姞鍏ョǔ瀹?`id: "/"`銆乣display_override` 鍜?`launch_handler` 鍋忓ソ銆傛敮鎸佽鑳藉姏鐨勬祻瑙堝櫒浼氭洿鍊惧悜浜庤仛鐒︽垨瀵艰埅宸叉湁瀹㈡埛绔紝闄嶄綆閲嶅鎵撳紑鐙珛 PWA 绐楀彛鐨勬鐜囷紱涓嶆敮鎸佺殑娴忚鍣ㄤ細蹇界暐璇ュ瓧娈点€?
- 鍏ュ彛鎭㈠鎻愮ず淇濇寔鍏抽棴鐘舵€併€傝繘鍏ョ綉椤?PWA 鏃朵笉浼氭樉绀?`Codex / 姝ｅ湪鎭㈠鐣岄潰 / 缁х画杩涘叆` 涔嬬被鐨勮鐩栨彁绀猴紝閬垮厤姝ｅ父鍒锋柊鏃惰鏃ч〉闈㈡彁绀烘墦鏂€?
- 娴呰壊涓婚涓昏儗鏅粠鍋忓喎鐏拌皟鏁翠负鏇存殩鐨勬祬鑹插簳鑹诧紝骞跺悓姝ユ棭鏈?`theme-color`锛屽噺灏戣繘鍏ユ祬鑹叉ā寮忔椂椤堕儴棰滆壊鍜岄〉闈㈣儗鏅笉涓€鑷寸殑闂姩銆?
- Public 鍖呯増鏈崌鍒?`0.1.2`锛屼究浜庡凡缁忛儴缃茬殑瀹炰緥閫氳繃鏇存柊鎻愮ず鍜岀増鏈彿纭杩欐鍙戝竷宸茬粡鐢熸晥銆?
- Public service worker 缂撳瓨鍗囩骇鍒?`codex-mobile-shell-v14`銆傚凡瀹夎鍒颁富灞忓箷鐨勬棫 PWA 鍙兘闇€瑕佸叧闂悗閲嶆柊鎵撳紑锛屾垨绛夊緟 service worker 婵€娲诲悗鍐嶅埛鏂颁竴娆★紝鎵嶈兘瀹屽叏鎷垮埌鏂扮殑 HTML銆丆SS銆丣S 鍜屾帹閫佺偣鍑婚€昏緫銆?

### 2026-05-11 Public 鍙戝竷璇存槑

鏈 public 鍙戝竷鍚堝叆浜?iPad 妯睆鍙屾爮甯冨眬浼樺寲銆傚畠鍙敼鍙樿緝瀹借Е鎺фí灞忚澶囦笂鐨勮彍鍗曞憟鐜版柟寮忥紝涓嶆敼鍙樻墜鏈恒€佺獎灞忋€乮Pad 绔栧睆鍜屾闈㈢鐨勪富瑕佷氦浜掋€?

- iPad 鎴栫被浼艰Е鎺у钩鏉垮湪妯睆銆佸搴﹁嚦灏戠害 `900px` 涓旈珮搴﹁嚦灏戠害 `600px` 鏃讹紝浼氭樉绀哄乏渚у父椹?session/sidebar 鍜屽彸渚у璇濆尯銆傝繖鏍锋í灞忎娇鐢ㄦ椂鍙互鐩存帴鍒囨崲绾跨▼锛屼笉闇€瑕佹瘡娆＄偣宸︿笂瑙掕彍鍗曘€?
- 鎵嬫満銆佺獎灞忕獥鍙ｅ拰 iPad 绔栧睆浠嶇劧浣跨敤鎶藉眽寮忎晶鏍忥紱涓诲璇濆尯缁х画鍗犳弧灞忓箷锛屽乏杈圭紭鍙虫粦鍜屽乏涓婅鑿滃崟鎸夐挳浠嶆寜鍘熼€昏緫鎵撳紑 session 鍒楄〃銆?
- 鍓嶇 JavaScript 鐨勨€滄槸鍚︽娊灞夋ā寮忊€濆垽鏂笌 CSS 鏂偣淇濇寔涓€鑷达紝閬垮厤妯睆骞虫澘涓?CSS 宸茬粡鏄剧ず鍙屾爮銆丣S 浠嶆寜鎶藉眽鐘舵€佸鐞嗙殑閿欎綅銆?
- 妯睆鍙屾爮妯″紡涓嬮殣钘忕Щ鍔ㄧ鑿滃崟鎸夐挳锛屽噺灏戦《閮ㄦ爮涓婄殑閲嶅鍏ュ彛锛涙闈㈠灞忕殑甯搁┗渚ф爮琛屼负涓嶅彈褰卞搷銆?
- Public service worker 缂撳瓨鍗囩骇鍒?`codex-mobile-shell-v15`銆傚凡缁忓畨瑁呭埌涓诲睆骞曟垨娴忚鍣ㄧ紦瀛樹腑鐨勬棫鐗堟湰鍙兘闇€瑕佸埛鏂颁竴娆★紝鎴栫瓑寰呮柊鐨?service worker 婵€娲诲悗锛屾墠鑳芥嬁鍒拌繖娆″竷灞€ CSS 鍜屽墠绔?JS銆?

### 2026-05-11 Public 鍙戝竷璇存槑锛堢画锛?

鏈 public 缁х画鍚堝叆鍓╀綑绉诲姩绔敼鍔紙PR #14銆?15銆?16銆?17銆?19锛夛紝閲嶇偣瑕嗙洊绾跨▼鍒涘缓鍏ュ彛銆佺Щ鍔ㄧ浜や簰鍙嶉銆佺嚎绋嬪垏鎹㈣瘖鏂拰妯″瀷/鎺ㄧ悊鍙绛栫暐銆?

- 鏂板绉诲姩绔晶鏍忊€滄柊寤哄璇濃€濆叆鍙ｏ細鍙厛閫?workspace锛屽啀鍙戦€侀鏉℃秷鎭垱寤烘柊浼氳瘽锛泈orkspace 涓嬫媺鍦ㄦ墜鏈虹浣跨敤鍙粴鍔ㄨ嚜瀹氫箟鍒楄〃锛岄伩鍏嶈搴曢儴杈撳叆鍖洪伄鎸°€?
- 杩愯涓拷鍔犺緭鍏ュ鍔犫€滃紩瀵尖€濆弽棣堬細褰撳綋鍓?turn 姝ｅ湪杩愯涓旇緭鍏ユ鏈夊唴瀹规椂锛屽彂閫佹寜閽樉绀轰负鈥滃紩瀵尖€濓紝骞舵彁渚涒€滃紩瀵间腑/宸查€佽揪/澶辫触/瀹屾垚鈥濈姸鎬佹彁绀猴紝闄嶄綆璇垽涓哄崱椤跨殑姒傜巼銆?
- 澧炲姞绾跨▼鍒囨崲涓庢仮澶嶈瘖鏂簨浠讹細璁板綍 `thread_switch_*`銆乣mobile_resume_slow`銆乣mobile_resume_error` 绛夊鎴风浜嬩欢锛屼究浜庡拰鏈嶅姟绔棩蹇楀榻愬垎鏋愬崱椤夸綅缃€?
- 鎵嬫満绔?Model/Reasoning 鏀逛负鍙灞曠ず锛氫粠褰撳墠绾跨▼鎴栭粯璁よ繍琛屾椂璇诲彇鏄剧ず鍊硷紝涓嶅啀鍦ㄦ墜鏈虹鎻愪緵鍙紪杈戜笅鎷夛紝涔熶笉鍐嶅湪娑堟伅鍙戦€併€佸帇缂╃画鎺ャ€佹柊寤哄璇濋鏉℃秷鎭腑鎻愪氦 `model/effort` 瀛楁銆?
- mux 涓?server 澧炲姞鍚屾鍋ュ悍鏃ュ織鍜屾棩蹇楄鍓紝闄嶄綆闀挎椂闂磋繍琛屽悗鐨勬棩蹇楄啫鑳€椋庨櫓骞舵彁楂樻帓闅滃彲瑙佹€с€?
- 鏈壒鍓嶇璧勬簮杈冨锛宲ublic service worker 缂撳瓨鍗囩骇鍒?`codex-mobile-shell-v16`銆傚凡瀹夎 PWA 鎴栧懡涓棫缂撳瓨鐨勬祻瑙堝櫒闇€瑕佸埛鏂颁竴娆℃垨绛夊緟 service worker 婵€娲诲悗鍐嶉獙璇佹渶鏂扮晫闈€?

### 2026-05-11 Public 鍙戝竷璇存槑锛堢画浜岋級

鏈 public 缁х画鍚堝叆 PR #21銆?22銆?23锛岄噸鐐规槸 iPad 妯睆杈撳叆鍖虹ǔ瀹氭€с€佺嚎绋嬪垏鎹㈠崱椤夸紭鍖栵紝浠ュ強妗岄潰绔敊杩囬€氱煡鍚庣殑琛ュ彂鑳藉姏銆?

- iPad 妯睆锛堢矖鎸囬拡 + landscape锛変笅锛孋omposer 鏀逛负涓よ绱у噾甯冨眬锛氱涓€琛屽睍绀鸿繍琛屾椂鎺у埗涓庨搴︼紝绗簩琛屽睍绀洪檮浠?杈撳叆妗?鍙戦€侊紝閬垮厤鍒嗗睆瀹藉害涓嬫帶浠舵尋鍘嬫垨閬尅銆?
- 鏂板妯睆杈撳叆鏃剁殑閿洏閬胯閫昏緫锛氬熀浜?`visualViewport` 璁＄畻閿洏鍗犵敤楂樺害锛屽湪骞虫澘妯睆鑱氱劍杈撳叆妗嗘椂鎶崌 Composer锛屽噺灏戦敭鐩樿鐩栬緭鍏ュ尯鐨勯棶棰樸€?
- 绾跨▼鍒囨崲涓庡埛鏂伴摼璺鍔犱腑姝㈡帶鍒讹細鍒囨崲绾跨▼浼氱粓姝㈡棫鐨?detail refresh/poll 璇锋眰锛岄伩鍏嶆參璇锋眰鍥炲啓瑕嗙洊褰撳墠绾跨▼锛岄檷浣庘€滃垏绾跨▼鍚庤繕鍦ㄧ瓑涓婁竴绾跨▼杩斿洖鈥濈殑鍗￠】鎰熴€?
- 杞鑺傚鏀逛负鍒嗙骇閫€閬匡細鐭椂闂寸ǔ瀹氬悗鑷姩鏀炬參鍒锋柊棰戠巼锛屽噺灏戞棤鏁堣姹傚拰鍓嶇璐熸媴锛屽悓鏃朵繚鎸佹椿璺冪嚎绋嬬殑鍙婃椂鏇存柊銆?
- mux 閲嶆斁绛栫暐鏇存柊锛氭闈㈢鐜板湪榛樿涔熷弬涓庡巻鍙查€氱煡閲嶆斁锛涘悓鏃?replay buffer 鏀逛负缂撳瓨瀹屾暣閫氱煡锛屽啀鎸夊鎴风绫诲瀷鍋氬彂閫佹椂瑁佸壀锛岄伩鍏嶆闈㈢閲嶈繛鍚庣己澶卞叧閿?turn/item 浜嬩欢銆?
- 鏂板鍥炲綊娴嬭瘯锛歚test/tablet-layout.test.js`銆乣test/mobile-polling.test.js`銆乣test/protocol.test.js`锛屽垎鍒鐩栧钩鏉挎í灞忓竷灞€銆佸垏绾跨▼涓閫昏緫銆佹闈㈢閲嶆斁琛ュ彂琛屼负銆?
- public service worker 缂撳瓨鍗囩骇鍒?`codex-mobile-shell-v17`銆傚凡瀹夎 PWA 鐨勮澶囧彲鑳介渶瑕佸埛鏂颁竴娆℃垨绛夊緟鏂?service worker 婵€娲诲悗鍐嶉獙璇佷互涓婃敼鍔ㄣ€?

### 2026-05-11 Public 鍙戝竷璇存槑锛堢画涓夛級

鏈 public 鍚堝叆 PR #18锛屽苟鎸夊綋鍓嶆寚浠や互 PR 鐨勪氦浜掍负鍑嗭細绾跨▼鍒楄〃宸︽粦鍔ㄤ綔浠庘€滃帇缂╃画鎺モ€濇敼涓衡€滃綊妗ｂ€濄€傝繖浼氳鐩栦笂涓€鐗堝湪绾跨▼琛屽乏婊戦噷鎻愪緵涓诲姩缁帴鐨勮涓恒€?

- 绾跨▼鍒楄〃琛屽乏婊戝悗鏄剧ず `褰掓。` 鎸夐挳銆傜偣鍑诲悗鍏堢‘璁わ紝纭鎵嶄細璋冪敤鍚庣褰掓。鎺ュ彛锛岄伩鍏嶈瑙︾洿鎺ラ殣钘忎細璇濄€?
- 鏂板 `POST /api/threads/<threadId>/archive`銆傚悗绔紭鍏堥€氳繃 app-server `thread/archive` 鎵ц褰掓。锛涘鏋滅嚎绋嬪凡缁忓綊妗ｃ€佹壘涓嶅埌鎴栨湰鍦扮姸鎬佸凡缁忔樉绀洪殣钘忥紝浼氭妸杩欑被鎯呭喌瑙嗕负骞傜瓑鎴愬姛銆?
- 绾跨▼鍒楄〃杩囨护澧炲己锛氭湇鍔＄浼氳鍙?`state_5.sqlite` 涓殑 archived 鐘舵€併€乣archived_sessions` 鐩綍銆佷互鍙?`.jsonl.bak/.backup/.old` 杩欑被澶囦唤 rollout 璺緞锛屾妸宸插綊妗ｆ垨澶囦唤浼氳瘽浠庡彲瑙佸垪琛ㄩ噷鎺掗櫎銆?
- 鍓嶇鍚屾闅愯棌 `.jsonl.bak/.backup/.old` 澶囦唤 rollout锛屽噺灏戝急缃戠粶鎴栨湰鍦扮姸鎬佸洖閫€鏃堕噸鏂版樉绀哄浠戒細璇濈殑姒傜巼銆?
- 淇濈暀瓒呴槇鍊艰鎯呴〉閲岀殑鈥滃帇缂╃画鎺モ€濇祦绋嬶紝涔熶繚鐣欓暱鎸夎彍鍗曢噷鐨勭画鎺ュ叆鍙ｏ紱鏈鍙敼鍙樼嚎绋嬭宸︽粦鍔ㄤ綔銆?
- 鏂板 `test/thread-archive.test.js`锛岃鐩栧乏婊戝綊妗ｉ€夋嫨鍣ㄣ€佸悗绔綊妗ｈ矾鐢便€佷互鍙婂悎骞跺悗鍙繚鐣欎竴涓?`mergeThreadStateFromStateDb` 鐨勯潤鎬佸洖褰掓鏌ャ€?
- public service worker 缂撳瓨鍗囩骇鍒?`codex-mobile-shell-v18`銆傚凡瀹夎 PWA 鐨勮澶囬渶瑕佸埛鏂版垨绛夊緟鏂?service worker 婵€娲诲悗锛屾墠鑳界湅鍒板乏婊戞寜閽枃妗堝拰琛屼负鍙樺寲銆?

### 2026-05-11 Public 鍙戝竷璇存槑锛堢画鍥涳級

鏈 public 鍚堝叆 PR #24 鍜?PR #25銆侾R #25 宸插寘鍚?PR #24 鐨勬彁浜わ紝鍥犳浠?PR #25 涓轰富鍚堝苟锛汸R #24 鐨?iPad 妯睆 Composer 婧㈠嚭淇涔熷寘鍚湪鏈鎻愪氦涓€?

- iPad 妯睆鍙屾爮甯冨眬鍐嶆鏀剁揣锛氬乏渚ф爮瀹藉害鏀逛负 `clamp(340px, 36vw, 400px)`锛屼富鍖哄拰渚ф爮閮借缃?`min-height: 0` / `max-height: 100%`锛岄伩鍏嶅垎灞忔垨妯睆鏃?Composer 婧㈠嚭鍙鍖哄煙銆?
- 绉婚櫎涓婁竴鐗堝熀浜?`visualViewport` 鐨?Composer 閿洏鎶崌閫昏緫锛屾敼涓洪€氳繃绋冲畾鐨勭綉鏍奸珮搴﹀拰瀹瑰櫒绾︽潫鎺у埗甯冨眬锛涜繖鍑忓皯浜嗘í灞忚緭鍏ユ椂鐢?transform 寮曡捣鐨勯澶栦綅绉婚闄┿€?
- Composer 椤堕儴鎺у埗鍖烘敼涓哄浐瀹氶珮搴?chip/card 甯冨眬锛歁odel 鍜?Reasoning 鍚堝苟涓轰竴涓彧璇诲瓧娈碉紝Permission 鏀逛负鍙瀛楁锛涙墜鏈虹涓嶅啀鎻愪氦 `permissionMode`锛岄伩鍏嶇Щ鍔ㄧ杩愯鏉冮檺鍜屾闈㈢绾跨▼璁剧疆涓嶄竴鑷淬€?
- 棰濆害鏄剧ず浠?`5灏忔椂 | 鍛ㄩ搴 鐨勫崟琛屾枃鏈敼涓轰袱涓嫭绔?quota chip锛屾樉绀哄墿浣欓搴﹀拰鐭牸寮忛噸缃椂闂达紝骞舵牴鎹墿浣欐瘮渚嬫樉绀烘甯搞€佽鍛娿€佸嵄闄╀笁绉嶉鑹层€?
- 鎵嬫満绐勫睆涓嬮殣钘忓崟鐙殑 Permission chip锛屾妸妯″瀷銆佹帹鐞嗗拰鏉冮檺鍘嬬缉鍒颁竴涓姸鎬?chip 鍐咃紱涓や釜棰濆害 chip 淇濇寔鍚屼竴琛屾樉绀猴紝鍑忓皯 Composer 鎺т欢鎹㈣鍜屾尋鍘嬨€?
- 鏂板 `test/composer-quota.test.js`锛屽苟鏇存柊 `test/tablet-layout.test.js`锛岃鐩?Composer chip銆乹uota chip銆佹墜鏈哄竷灞€銆佸钩鏉挎í灞忓竷灞€鍜屽浐瀹氶珮搴︽帶鍒躲€?
- public service worker 缂撳瓨鍗囩骇鍒?`codex-mobile-shell-v34`銆傚凡瀹夎 PWA 鐨勮澶囬渶瑕佸埛鏂版垨绛夊緟鏂?service worker 婵€娲诲悗锛屾墠鑳芥嬁鍒版柊鐨?Composer CSS/JS銆?

### 2026-05-12 Public 鍙戝竷璇存槑

鏈 public 璋冩暣 macOS 涓€閿?shared launcher 鐨勮嚜鍔ㄧ鍙ｉ€夋嫨閫昏緫锛岄伩鍏?Codex Mobile Web 鍦ㄦ湭鏄惧紡鎸囧畾绔彛鏃惰惤鍒板父瑙佺殑鐩搁偦鏈嶅姟绔彛 `8797`銆傚湪鍚屼竴鍙版満鍣ㄤ笂鍚屾椂閮ㄧ讲澶氫釜鏈湴 Agent Web 鏈嶅姟鏃讹紝姣忎釜鏈嶅姟蹇呴』浣跨敤涓嶅悓鐩戝惉绔彛锛屽灞?Tailscale Serve / 鍙嶅悜浠ｇ悊涔熷繀椤绘寚鍚戝搴旀湇鍔＄殑瀹為檯绔彛銆?

- `start-codex-shared-mobile-macos.sh` 鏂板榛樿淇濈暀绔彛鍒楄〃锛岄粯璁ゅ€间负 `8797`銆傝嚜鍔ㄧ鍙ｆā寮忎粛浠?`8789` 鍒?`8899` 閲岄€夋嫨绗竴涓彲鐢ㄧ鍙ｏ紝浣嗕細璺宠繃淇濈暀绔彛銆?
- 鏂板 `CODEX_MOBILE_RESERVED_PORTS` 鐜鍙橀噺銆乣--reserved-ports <csv>` 鍙傛暟鍜?`--no-reserved-ports` 寮€鍏炽€傞儴缃茶€呭彲浠ユ寜瀹為檯鐜澧炲姞淇濈暀绔彛锛屼緥濡?`CODEX_MOBILE_RESERVED_PORTS=8797,8787`锛涘鏋滅‘瀹炶鍏佽鎵€鏈夌鍙ｅ弬涓庤嚜鍔ㄩ€夋嫨锛屽彲浠ユ樉寮忓叧闂繚鐣欏垪琛ㄣ€?
- 濡傛灉鐢ㄦ埛鏄惧紡浼犲叆 `--port 8797`锛岃剼鏈細鐩存帴鎶ラ敊璇存槑璇ョ鍙ｈ淇濈暀锛岃€屼笉鏄户缁惎鍔ㄥ埌鍙兘涓庡叾浠栨湇鍔℃贩娣嗙殑鐩爣绔彛銆?
- Windows 榛樿鍚姩鑴氭湰鍜?Node 鏈嶅姟榛樿绔彛浠嶆槸 `8787`銆傛湰娆″彧鏀瑰彉 macOS 涓€閿?shared launcher 鐨勮嚜鍔ㄧ鍙ｉ€夋嫨绛栫暐锛屼笉鏀瑰彉宸叉湁鎵嬪姩鎸囧畾绔彛鐨勯儴缃叉柟寮忋€?
- 閮ㄧ讲鍚庨渶瑕佸悓鏃舵鏌ヤ袱灞傜鍙ｏ細鏈湴鐩戝惉绔彛鐢?`lsof` / `netstat` / `Get-NetTCPConnection` 纭锛汿ailscale Serve 鎴栧叾浠栧弽鍚戜唬鐞嗙殑 target 蹇呴』鎸囧悜 Codex 鐨勫疄闄呯鍙ｏ紝渚嬪 `127.0.0.1:8787` 鎴栬剼鏈墦鍗板嚭鐨勮嚜鍔ㄧ鍙ｃ€?

鏈 public 鍚屾杩樺姞鍏ヤ簡绉诲姩绔鐢ㄩ〉闈㈢缉鏀剧殑琛屼负锛岄伩鍏?iOS/PWA 鎴栫Щ鍔ㄦ祻瑙堝櫒鍥犱负鍙屽嚮銆佹崗鍚堟墜鍔挎妸鏁翠釜搴旂敤椤甸潰鏀惧ぇ锛屽鑷?Composer銆侀《閮ㄦ爮鍜岀嚎绋嬪唴瀹归敊浣嶃€傞槄璇诲昂瀵稿簲閫氳繃搴旂敤鍐呭瓧浣撳ぇ灏忚缃皟鏁达紝鑰屼笉鏄緷璧栨祻瑙堝櫒椤甸潰缂╂斁銆?

- `public/index.html` 鐨?viewport 閿佸畾涓?`minimum-scale=1`銆乣maximum-scale=1`銆乣user-scalable=no`锛屽苟淇濈暀 `viewport-fit=cover` 浠ョ户缁€傞厤 iOS 瀹夊叏鍖恒€?
- 椤甸潰鏈€鏃╂湡鑴氭湰浼氭嫤鎴?WebKit 鐨?`gesturestart` / `gesturechange` / `gestureend`銆乣dblclick` 鍜岀煭鏃堕棿鍙屽嚮 `touchend`锛岀敤浜庤鐩?iOS Home Screen / Safari 涓?viewport 瑙勫垯涓嶅畬鍏ㄧ敓鏁堢殑鎯呭喌銆?
- `public/styles.css` 鍦ㄦ牴椤甸潰涓婅缃?`touch-action: pan-x pan-y`锛屼繚鐣欐甯镐笂涓嬫粴鍔ㄣ€佸乏鍙虫粦鑿滃崟/绾跨▼鎵嬪娍锛屼絾涓嶅厑璁告祻瑙堝櫒鎶婃墜鍔胯В閲婃垚椤甸潰缂╂斁銆?
- `public/sw.js` 鐨?PWA shell cache 鍗囩骇鍒?`codex-mobile-shell-v35`銆傚凡缁忓畨瑁呭埌涓诲睆骞曟垨鍛戒腑鏃х紦瀛樼殑瀹㈡埛绔渶瑕佸埛鏂颁竴娆°€佸叧闂噸寮€锛屾垨绛夊緟鏂扮殑 service worker 婵€娲诲悗锛屾墠鑳芥嬁鍒扮鐢ㄧ缉鏀剧殑 HTML/CSS/JS銆?
- 鏂板 `test/mobile-viewport.test.js`锛岃鐩?viewport 閿佸畾銆佹棭鏈熸墜鍔挎嫤鎴€佹牴 touch-action 浠ュ強 service worker cache 鐗堟湰锛岄伩鍏嶅悗缁?public/private 鍚屾鏃朵涪澶辫繖绫荤Щ鍔ㄧ绾︽潫銆?
- Public 鍖呯増鏈崌鍒?`0.1.3`锛屾柟渚垮凡缁忛儴缃茬殑瀹炰緥閫氳繃鐗堟湰鍙峰拰鏇存柊鎻愮ず纭鏈绔彛淇濈暀涓庣鐢ㄩ〉闈㈢缉鏀惧彂甯冨凡缁忕敓鏁堛€?

鏈 public 杩藉姞婢勬竻鑷洿鏂板畬鎴愬悗鐨勯噸鍚涓恒€傚疄闄呮洿鏂版祦绋嬪凡缁忚兘瀹屾垚 fast-forward 骞堕€€鍑烘棫 Node 鏈嶅姟锛涘鏋滈儴缃叉柟寮忔病鏈夊閮ㄧ洃鐫ｈ繘绋嬶紝椤甸潰浼氭柇寮€杩炴帴骞跺仠鍦ㄢ€滃凡鏇存柊浣嗘湇鍔℃湭閲嶆柊鍚姩鈥濈殑鐘舵€侊紝闇€瑕佸湪閮ㄧ讲鏈烘墜鍔ㄦ墽琛屽師鏉ョ殑鍚姩鍛戒护銆?

- 鑷洿鏂板彲鐢ㄦ彁绀轰笉鍐嶇畝鍗曞啓鎴愨€滅偣鍑诲悗鎷夊彇骞堕噸鍚€濓紝鑰屾槸璇存槑鏇存柊鍚庢湇鍔′細閫€鍑猴紝骞朵緷璧?Windows 鍚姩浠诲姟銆亀indowless supervisor 鎴?macOS shared launcher 鎷夎捣銆?
- 鐐瑰嚮鏇存柊鍓嶇殑纭妗嗗鍔犳墜鍔ㄩ儴缃茶鏄庯細`node server.js`銆乣npm start` 鎴栦竴娆℃€?shell 鍚姩娌℃湁鑷姩閲嶅惎鑳藉姏锛屾洿鏂版垚鍔熷悗闇€瑕佷汉宸ラ噸鍚€?
- 鏇存柊宸插簲鐢ㄥ悗鐨勭増鏈?pill 鏂囨浠庘€滈噸鍚腑鈥︹€濊皟鏁翠负鈥滅瓑寰呴噸鍚€︹€濓紝閬垮厤璇鐢ㄦ埛浠ヤ负褰撳墠 Node 杩涚▼鑷繁杩樺湪瀹屾垚閲嶅惎銆?
- 杩炴帴鐘舵€佷細鍦ㄦ洿鏂版垚鍔熷悗鎻愮ず鈥滃杩炴帴鏂紑涓旀湭鑷姩鎭㈠锛岃鍦ㄩ儴缃叉満鎵嬪姩閲嶅惎鈥濓紝瀵瑰簲鐢ㄦ埛鍦ㄥ彟涓€鍙伴儴缃叉満涓婅瀵熷埌鐨勫疄闄呯幇璞°€?
- 鏂板 `test/app-update.test.js`锛岃鐩栧墠绔彁绀哄拰 README 涓叧浜?supervisor/manual restart 鐨勮鏄庯紝閬垮厤鍚庣画鍚屾鏃堕€€鍥炲惈绯婃枃妗堛€?
- Public 鍖呯増鏈崌鍒?`0.1.4`锛屼究浜庡凡閮ㄧ讲瀹炰緥閫氳繃鐗堟湰鍙风‘璁ゆ湰娆¤嚜鏇存柊鎻愮ず淇宸茬敓鏁堛€?

### 2026-05-14 Public 鍙戝竷璇存槑

鏈 public 鍙戝竷鍚屾涓ら」绉诲姩绔樉绀轰慨澶嶏紝閲嶇偣鏄鍏紑閮ㄧ讲鍦ㄦ墜鏈哄ぇ瀛椾綋鍜屽崗浣?Agent 鍦烘櫙涓嬩繚鎸佸彲璇汇€佸彲鎿嶄綔銆?

- 鏂板 `collabAgentToolCall` 鐨勪笓闂ㄦ覆鏌撱€傝繃鍘昏繖绫诲崗浣?Agent 璋冪敤浼氭寜鏈煡椤圭洰鐩存帴灞曞紑瀹屾暣 JSON锛屾墜鏈哄睆骞曚笂浼氬嚭鐜板緢闀跨殑宸ュ叿璋冪敤缁撴瀯锛涚幇鍦ㄤ細鏄剧ず涓虹揣鍑戠殑鈥滃崗浣?Agent鈥濆崱鐗囷紝浼樺厛灞曠ず宸ュ叿鍚嶃€佺姸鎬併€丄gent銆佺嚎绋嬪拰浠诲姟鎽樿銆?
- 鍘熷 JSON 娌℃湁涓㈠純銆傞渶瑕佹帓鏌ユ椂锛屽彲浠ュ睍寮€鍗＄墖閲岀殑鈥滃師濮?JSON鈥濊鎯呭苟澶嶅埗瀹屾暣鍐呭锛涙甯搁槄璇绘椂榛樿鎶樺彔锛岄伩鍏嶉樆鏂璇濇祦銆?
- 鎵嬫満绔?Composer 鐨勯搴﹀崱鐗囧仛浜嗚交閲忓竷灞€淇銆傚洓涓繍琛屾椂鍗＄墖浠嶄繚鎸佹帴杩戠瓑瀹斤紝鍙粰鍙充晶棰濆害鍗＄墖澧炲姞灏戦噺瀹藉害锛屽苟鍘嬬缉棰濆害鍐呴儴闂磋窛锛岃В鍐冲ぇ瀛椾綋涓嬪懆棰濆害鐧惧垎鍙疯鎴柇鐨勯棶棰樸€?
- 棰濆害璇︽儏闈㈡澘鍜岀幇鏈?5 灏忔椂 / 鍛ㄩ搴︽暟鎹潵婧愪笉鍙橈紱鏈鍙皟鏁寸獎灞忔憳瑕佹樉绀猴紝涓嶆敼鍙樺悗绔檺棰濊В鏋愩€佹ā鍨嬮檺棰濆垎缁勬垨鍙戦€侀€昏緫銆?
- Public service worker 缂撳瓨鍗囩骇鍒?`codex-mobile-shell-v42`銆傚凡缁忓畨瑁呭埌涓诲睆骞曠殑 PWA 鍙兘闇€瑕佸埛鏂般€佸叧闂噸寮€锛屾垨绛夊緟鏂?service worker 婵€娲诲悗锛屾墠鑳芥嬁鍒版柊鐨?CSS/JS銆?
- Public 鍖呯増鏈崌绾у埌 `0.1.5`锛屼究浜庨儴缃茶€呴€氳繃鐗堟湰鍙峰拰鑷洿鏂版彁绀虹‘璁ゆ湰娆″墠绔樉绀轰慨澶嶅凡缁忕敓鏁堛€?

### 2026-05-14 Public 鍙戝竷璇存槑锛堢画锛?

鏈 public 鍙戝竷缁х画鍚屾绉诲姩绔璇濋槄璇讳綋楠屼慨澶嶏紝閲嶇偣澶勭悊闀?turn 缁撴潫鍚庨毦浠ュ洖鍒板洖澶嶅唴瀹广€佷互鍙?live 杈撳嚭鏈熼棿鐢ㄦ埛鎵嬪姩婊氬姩浼氳鑷姩璐村簳瑕嗙洊鐨勯棶棰樸€?

- 鏂板鈥滃洖鍒版湰杞洖澶嶁€濈殑鍚戜笂娴姩鎸夐挳銆傚畠鍙湪褰撳墠绾跨▼鏈€杩戜竴杞垰瀹屾垚銆侀〉闈㈠凡缁忓湪搴曢儴闄勮繎銆佷笖鏈疆鏈€鍚庝竴鏉?Codex 鍥炲浣嶄簬鍙鍖轰笂鏂规椂鍑虹幇锛涚偣鍑诲悗浼氬畾浣嶅埌鏈疆鏈€鍚庝竴鏉?`agentMessage`锛屾柟渚夸粠搴曢儴鍥炲埌鎬荤粨/鍥炲鍐呭銆?
- 淇濈暀鍘熸湁鈥滃洖鍒板簳閮ㄢ€濈殑鍚戜笅鎸夐挳銆備笉鍦ㄥ簳閮ㄦ椂浠嶆樉绀哄悜涓嬫寜閽紱鐢ㄦ埛鐐瑰嚮鍚庝細鍥炲埌搴曢儴锛屽苟鎭㈠褰撳墠 turn 鐨勮嚜鍔ㄨ创搴曡涓恒€?
- live 杈撳嚭鏈熼棿鏂板鎵嬪姩婊氬姩璇嗗埆銆傜敤鎴峰湪瀵硅瘽鍖?touch銆乸ointer 鎴栨粴杞粴鍔ㄥ悗锛屽鏋滃綋鍓?turn 浠嶅湪杈撳嚭锛屽悗缁閲忎笉浼氱户缁己鍒舵粴鍒板簳閮紱杩欒兘淇濈暀鐢ㄦ埛姝ｅ湪鏌ョ湅鐨勫洖鎵т綅缃€傜敤鎴疯嚜宸卞洖鍒板簳閮ㄦ垨鐐瑰嚮鍚戜笅鎸夐挳鍚庯紝鑷姩璐村簳鎭㈠銆?
- 鎵嬫満绔搴︽憳瑕佺户缁繚鐣?5 灏忔椂棰濆害鍜屽懆棰濆害涔嬮棿鐨勭揣鍑戝垎鍓茬偣锛屽苟缁存寔涓婁竴鐗堢殑绐勫睆瀹藉害淇锛岄伩鍏嶅ぇ瀛椾綋涓嬪懆棰濆害鐧惧垎鍙疯鎴柇銆?
- Public service worker 缂撳瓨鍗囩骇鍒?`codex-mobile-shell-v43`銆傚凡缁忓畨瑁呭埌涓诲睆骞曠殑 PWA 闇€瑕佸埛鏂般€佸叧闂噸寮€锛屾垨绛夊緟鏂扮殑 service worker 婵€娲诲悗锛屾墠鑳芥嬁鍒版柊鐨勬粴鍔ㄦ帶鍒惰剼鏈拰鏍峰紡銆?
- Public 鍖呯増鏈崌绾у埌 `0.1.6`锛屼究浜庨儴缃茶€呴€氳繃鐗堟湰鍙峰拰鑷洿鏂版彁绀虹‘璁ゆ湰娆＄Щ鍔ㄧ婊氬姩琛屼负淇宸茬粡鐢熸晥銆?

### 2026-05-14 Public 鍙戝竷璇存槑锛堢画浜岋級

鏈 public 鍙戝竷璋冩暣鈥滃洖鍒版湰杞洖澶嶁€濈殑瑙﹀彂閫昏緫銆備笂涓€鐗堟寜閽細鏍规嵁鏈€杩戝畬鎴愮殑 turn 鑷姩鍑虹幇锛屽悗鍙扮嚎绋嬪垰瀹屾垚鍚庡垏鎹㈣繘鍘讳篃鍙兘鍑虹幇锛涜繖涓庡疄闄呴槄璇诲姩浣滀笉瀹屽叏涓€鑷淬€傛湰鐗堟敼涓哄彧鍦ㄧ敤鎴蜂富鍔ㄥ悜涓婃粴鍔ㄥ綋鍓嶅璇濆尯鍚庡嚭鐜帮紝琛ㄧず鐢ㄦ埛鏄庣‘鎯充粠搴曢儴鍥炵湅鏈疆鍥炵瓟鍐呭銆?

- 鈥滃洖鍒版湰杞洖澶嶁€濇寜閽笉鍐嶅洜涓虹嚎绋嬪垰瀹屾垚銆佺嚎绋嬫湭璇绘垨鍒囨崲鍒板悗鍙板畬鎴愮嚎绋嬭€岃嚜鍔ㄦ樉绀恒€傝繘鍏ョ嚎绋嬪悗濡傛灉娌℃湁鎵嬪姩鍚戜笂婊氬姩锛岄〉闈㈠彧淇濈暀姝ｅ父鐨勫簳閮ㄩ槄璇荤姸鎬併€?
- 鐢ㄦ埛鍦ㄥ綋鍓?live turn 鎴栨渶杩戝畬鎴愮殑鏈€鏂?turn 涓墜鍔ㄥ悜涓婃粴鍔ㄦ椂锛屽墠绔細璁板綍鏈疆鍥炵瓟閿氱偣锛岀劧鍚庢樉绀哄悜涓婃诞鍔ㄦ寜閽€傜偣鍑诲悗瀹氫綅鍒版湰杞涓€鏉?`agentMessage`锛屼篃灏辨槸鏈鍥炵瓟鐨勮捣濮嬩綅缃紱濡傛灉娌℃湁 `agentMessage`锛屽啀鍥為€€鍒版湰杞涓€涓潪鐢ㄦ埛銆侀潪 live-operation 椤广€?
- 鎸夐挳浠嶇劧闄愬埗鍦ㄨ繎鏈熶笂涓嬫枃鍐咃細褰撳墠姝ｅ湪杈撳嚭鐨?turn 鍙互瑙﹀彂锛涘凡瀹屾垚 turn 鍙湪鐜版湁 10 鍒嗛挓绐楀彛鍐呰Е鍙戯紝閬垮厤寰堜箙浠ュ墠鐨勬棫浼氳瘽闅忎究涓婃粦涔熷嚭鐜版湰杞烦杞彁绀恒€?
- 鈥滃洖鍒板簳閮ㄢ€濆悜涓嬫寜閽拰鈥滃洖鍒版湰杞洖澶嶁€濆悜涓婃寜閽幇鍦ㄥ彲浠ュ悓鏃跺瓨鍦ㄣ€傚悜涓婃寜閽湪鏍峰紡涓婂悜宸﹂敊寮€锛岄伩鍏嶄袱涓诞鍔ㄦ寜閽噸鍙狅紱鐐瑰嚮鍚戜笅鎸夐挳浼氭竻鎺夋湰杞洖澶嶈烦杞姸鎬併€?
- live 杈撳嚭鏈熼棿鐨勬墜鍔ㄦ粴鍔ㄦ殏鍋滆嚜鍔ㄨ创搴曡涓虹户缁繚鐣欍€傛湰娆″彧鏄皟鏁村悜涓婅烦杞寜閽殑鏄剧ず鏉′欢鍜岃烦杞洰鏍囷紝涓嶆敼鍙樺彂閫併€佺嚎绋嬭鍙栥€侀搴︽樉绀烘垨鍚庣 app-server/mux 琛屼负銆?
- Public service worker 缂撳瓨鍗囩骇鍒?`codex-mobile-shell-v44`銆傚凡缁忓畨瑁呭埌涓诲睆骞曠殑 PWA 闇€瑕佸埛鏂般€佸叧闂噸寮€锛屾垨绛夊緟鏂扮殑 service worker 婵€娲诲悗锛屾墠鑳芥嬁鍒版柊鐨勬粴鍔ㄦ寜閽剼鏈拰鏍峰紡銆?
- Public 鍖呯増鏈崌绾у埌 `0.1.7`锛屼究浜庨儴缃茶€呴€氳繃鐗堟湰鍙峰拰鑷洿鏂版彁绀虹‘璁ゆ湰娆℃粴鍔ㄦ寜閽€昏緫淇宸茬粡鐢熸晥銆?

### 2026-05-14 Public 鍙戝竷璇存槑锛堢画涓夛級

鏈 public 鍙戝竷闆嗘垚涓や釜鍏紑 PR锛歚#31 鍒锋柊绾跨▼璇︽儏鏍囬鏉ユ簮` 鍜?`#32 闅愯棌涓嶅彲鐢ㄧ殑鎺ㄩ€佸叆鍙銆傜洰鏍囨槸鍑忓皯绉诲姩绔垪琛?璇︽儏鏄剧ず婊炲悗锛屽苟闄嶄綆鏅€?HTTP 灞€鍩熺綉閮ㄧ讲鏃剁殑閫氱煡鍏ュ彛鍣煶銆?

- 绾跨▼璇︽儏璇诲彇鐜板湪浼氬湪宸叉湁 `state_5.sqlite` 鎴栧垰鍒涘缓绾跨▼缂撳瓨鎽樿鏃讹紝鍐嶅皾璇曚粠 app-server 鐨?`thread/list` display summary 鍒锋柊鏍囬銆乸review銆乧wd銆乽pdatedAt 鍜?status銆傝繖鏍风Щ鍔ㄧ璇︽儏椤垫洿瀹规槗鏄剧ず app-server 褰撳墠鏍囬锛岃€屼笉鏄仠鐣欏湪鏈湴鏃ф憳瑕併€?
- 杩欐鍒锋柊鍙悎骞跺睍绀哄瓧娈碉紝涓嶈鐩?model銆乺easoning銆乻andbox銆乤pproval 绛夎繍琛屾椂瀛楁銆傝繍琛屾椂缁ф壙鍜屽彂閫佸弬鏁颁粛浠ユ湰鍦扮姸鎬?绾跨▼涓婁笅鏂囦负鍑嗭紝閬垮厤鏍囬鍒锋柊褰卞搷鍚庣画 turn 鐨勬ā鍨嬨€佹帹鐞嗙瓑绾ф垨鏉冮檺璁剧疆銆?
- Public service worker 缂撳瓨鍗囩骇鍒?`codex-mobile-shell-v45`銆傚凡缁忓畨瑁呭埌涓诲睆骞曠殑 PWA 闇€瑕佸埛鏂般€佸叧闂噸寮€锛屾垨绛夊緟鏂扮殑 service worker 婵€娲诲悗锛屾墠鑳芥嬁鍒版湰娆″墠绔樉绀哄彉鍖栥€?
- Public 鍖呯増鏈崌绾у埌 `0.1.8`锛屼究浜庨儴缃茶€呴€氳繃鐗堟湰鍙峰拰鑷洿鏂版彁绀虹‘璁ゆ湰娆?PR 闆嗘垚宸茬粡鐢熸晥銆?

## Current Update Notes

This section summarizes the current integration behavior for someone cloning or taking over the repository.

### Shared Desktop/Mobile Stream

- Windows Desktop live sync is implemented through `codex-app-server-mux.js` and `start-codex-desktop-shared.ps1`.
- macOS scripts are included and the implementation approach is documented, but Desktop live sync still needs verification on a real Mac/Codex Desktop build.
- When Mobile Web detects a shared mux endpoint, it treats that endpoint as the required app-server for the current process lifetime. If the shared endpoint disconnects, Mobile Web reports the shared-stream error instead of silently starting an independent app-server.
- `-RequireSharedAppServer` / `CODEX_MOBILE_REQUIRE_SHARED_APP_SERVER=1` enforces the same rule even if Mobile Web starts before any mux endpoint exists.
- `CODEX_MUX_KEEP_ALIVE=1` keeps the mux and real app-server alive after Codex Desktop exits, so Mobile Web can continue using the same live stream.
- Starting Desktop again through the shared launcher attaches it to the existing mux endpoint instead of creating a second app-server.

### Mux Replay And Reconnect

- The mux keeps a bounded replay buffer for recent app-server notifications:
  - `turn/*`
  - `item/*`
  - `thread/*`
  - `account/rateLimits/updated`
- On `initialize`, Mobile Web receives unresolved server requests plus buffered notifications, so reconnecting or refreshing the phone browser can catch up within the replay window.
- Pending approval/server requests are replayed to all clients because they can block the active turn.
- Historical notification replay is now enabled for both Mobile Web and Desktop by default. Use `CODEX_MUX_REPLAY_DESKTOP_NOTIFICATIONS=0` if you need to disable Desktop replay for diagnostics.
- Replay buffer entries are stored as full notifications and are compacted only when a mobile client is actually sent the message. This keeps Desktop reconnect replay fidelity while preserving Mobile payload controls.
- TCP client backpressure is treated as a normal `drain` condition. The mux logs the delay but does not disconnect Desktop or Mobile Web just because one write returned `false`.
- Events missed before the mux replay buffer existed cannot be reconstructed from mux memory. Future offline intervals are covered within the configured buffer size and age.

### Approval Control

- Mobile Web renders app-server approval requests as cards in the current thread.
- Supported approval families include command execution, file change, and permission-profile requests.
- Each pending card exposes:
  - `鍏佽涓€娆
  - `鏈細璇濆厑璁竊
  - `鎷掔粷`
- The approval response goes back through the same shared app-server stream. This avoids creating a separate stream just to answer permissions.
- Approval cards render inside their associated turn when a `turnId` is available. After the request is answered, the large card collapses to a one-line status instead of remaining as a full card at the bottom of the conversation.

### Message Submission And Active Turns

- The browser sends a `clientSubmissionId` with each message submission.
- For modern clients that send `clientSubmissionId`, the server deduplicates only by that id. This prevents an intentional repeated short message, such as `continue`, from being incorrectly suppressed as duplicate content.
- For older clients that do not send `clientSubmissionId`, the server falls back to a content fingerprint from thread id, active turn id, cwd, model, effort, message text, and attachment metadata.
- If the same request id, or the same legacy content fingerprint, is repeated within `CODEX_MOBILE_MESSAGE_DEDUPE_WINDOW_MS`, the server returns the original in-flight/completed result and does not call `turn/start` or `turn/steer` again.
- During an active turn, Mobile Web posts the active turn id. The server uses app-server `turn/steer` when available so Desktop and Mobile stay on the same active stream.
- After a successful active-turn `turn/steer`, the server also sends a deterministic mux-local `mux/userMessage` echo keyed by `clientSubmissionId`. This makes the user's mid-turn input visible in Mobile Web even when the app-server accepts the steering request without replaying a user-message item.
- Message submission now writes compact server-side `[message-submit]` diagnostics for received, empty, completed, and failed submissions. These logs include ids and counts, not raw message text.
- The browser can post compact `[client-event]` diagnostics such as UI stalls, send stalls, send-button no-submit cases, and send failures. These events are best-effort and are used only for local operational diagnosis.
- The browser preserves `mux-user-*` user-message echo items during thread refresh merges, because these synthetic visible inputs may not exist in the durable thread snapshot returned by app-server.
- For new turns, Mobile Web reads the thread's last rollout `turn_context` plus `state_5.sqlite` metadata and forwards the inherited approval policy, sandbox policy, reasoning summary, and configured verbosity where the app-server protocol supports it. This keeps Mobile Web turns aligned with the thread permissions that Desktop is using.
- Full-access threads are normalized for Mobile Web new turns: if the inherited sandbox is `danger-full-access`, or the permission profile grants root write access, Mobile Web sends `approvalPolicy: "never"` when the persisted approval mode is missing or still `on-request`. This matches the user-facing "full access" expectation and avoids redundant command approval cards on new turns.
- The composer permission chip displays the current thread/default permission as read-only status after model/reasoning. Mobile Web does not send a mobile-selected `permissionMode`; it follows the current thread runtime settings and the local `%USERPROFILE%\.codex\config.toml` defaults that the server resolves.
- The older mux-local `mux/userMessage` echo is still retained as a fallback for app-server builds that do not support `turn/steer`.

### Mobile UI Stability

- Conversation rendering uses a lightweight keyed DOM patcher so status polls and no-op refreshes do not replace the whole conversation.
- Live reasoning deltas update the timer activity label but do not create visible conversation rows.
- Mobile foreground recovery handles `visibilitychange`, `pageshow`, `focus`, `orientationchange`, `visualViewport` changes, and window resize.
- On iOS, returning from input-method or permission screens can leave a stale/blank composited viewport. The app maintains a JS-driven `--app-height` and runs several lightweight visual recovery passes after resume.
- Uploaded image messages render as centered thumbnails, not full-width raw images or data URLs.
- Non-image uploads are stored locally and referenced by absolute path in the message text.

### Mobile Session List And Copy Actions

- Theme preference is stored in `localStorage` as `codexMobileTheme`, with accepted values `system`, `dark`, and `light`. The early inline script applies the theme before the app bundle loads, reducing flash between dark and light modes.
- Font-size preference is stored in `localStorage` as `codexMobileFontSize`, with accepted values `small`, `default`, `large`, `xlarge`, and `xxlarge`. It lives in the same settings panel as theme selection instead of a separate sidebar-header dropdown, so display settings share one consistent mobile control surface.
- The session list can be opened through the menu button or a left-edge right-swipe gesture on overlay layouts. Opening the list is intentionally fast: existing list data is rendered immediately, and Mobile Web only performs a silent background refresh when the cached list is older than 60 seconds.
- Thread rows now support a long-press action sheet. Rename calls `PATCH /api/threads/<threadId>/name` with a max 120-character name; the server tries several app-server thread-title methods and returns `501` if the connected app-server does not support renaming.
- The long-press and swipe handlers avoid iOS text-selection side effects on thread cards by disabling selection on action rows and preserving text selection only inside editable rename controls.
- Copy buttons use the browser Clipboard API on secure contexts and fall back to a hidden textarea plus `execCommand("copy")` where needed. The copied text is kept only in memory for the current render cycle and is not persisted.

### Self Update

- On server startup, Mobile Web schedules a background `git fetch` against `CODEX_MOBILE_UPDATE_REMOTE` / `CODEX_MOBILE_UPDATE_BRANCH`, defaulting to `origin/main`.
- The browser also checks update status after login and displays it in the sidebar version pill. The pill stays passive when the checkout is current or when Git metadata is unavailable.
- Clicking an available update asks for confirmation and then runs a fast-forward-only update. It refuses to run when the current branch is not the configured branch, the working tree is dirty, or the local branch is ahead/diverged.
- After a successful fast-forward, the server sends the HTTP response and exits after a short delay. The normal Windows hidden startup wrapper supervises the listener and starts it again from the updated files.
- Manual starts such as `node server.js`, `npm start`, or a one-shot shell command do not include a supervisor. Those deployments apply the update, exit the old Node process, and then require the operator to manually restart the same service command.
- The update action only changes tracked repository files. Runtime state under `<repo>/.runtime`, such as `access_key`, uploads, logs, and local service files, remains untracked and is not overwritten.

中文说明：需要自动拉起的部署，应通过 Windows 启动任务、windowless supervisor 或 macOS shared launcher 运行。直接手动运行 `node server.js`、`npm start` 或一次性 shell 命令时，自更新会完成文件更新并停止旧服务，但不会凭空创建新的 Node 进程；这时需要在部署机重新执行启动命令。

涓枃璇存槑锛?

- 鏈?public 鐗堟湰鎶婅嚜鏇存柊鑳藉姏鏀惧埌渚ц竟鏍忕増鏈綅缃€傜櫥褰曞悗浼氬悗鍙版鏌ュ綋鍓嶄粨搴撶殑 `origin/main` 鏄惁鏈夋柊鎻愪氦锛涙湁鍙畨鍏ㄦ洿鏂扮殑鎻愪氦鏃讹紝鐗堟湰 pill 浼氭樉绀烘洿鏂版彁绀恒€?
- 鐐瑰嚮鏇存柊鎻愮ず鍚庝細鍏堝脊鍑虹‘璁ゆ銆傜‘璁ゅ悗鍙墽琛?fast-forward 鏇存柊锛屼笉浼氭墽琛?reset銆佸己鍒惰鐩栨垨鍚堝苟鍐茬獊澶勭悊銆?
- 濡傛灉鏈湴 public 閮ㄧ讲鐩綍鏈夋湭鎻愪氦鏀瑰姩銆佸綋鍓嶅垎鏀笉鏄?`main`銆佹湰鍦版彁浜ら鍏堣繙绔垨涓庤繙绔垎鍙夛紝鑷姩鏇存柊浼氭嫆缁濇墽琛屽苟鎻愮ず鍘熷洜銆傝繖鏍峰彲浠ラ伩鍏嶈鐩栭儴缃茶€呰嚜宸辩殑鏈湴淇敼銆?
- 鏇存柊鎴愬姛鍚庯紝Node 鏈嶅姟浼氬湪杩斿洖鍝嶅簲鍚庨€€鍑猴紱Windows 闅愯棌鍚姩 supervisor 浼氶噸鏂版媺璧锋湇鍔°€傛墜鍔ㄥ惎鍔ㄥ満鏅笅锛屽鏋滄病鏈?supervisor锛岄渶瑕佺敤鎴锋寜鍘熷惎鍔ㄥ懡浠ら噸鏂板惎鍔ㄣ€?
- 闇€瑕佽嚜鍔ㄦ媺璧风殑閮ㄧ讲锛屽簲閫氳繃 Windows 鍚姩浠诲姟銆亀indowless supervisor 鎴?macOS shared launcher 杩愯銆傜洿鎺ユ墜鍔ㄨ繍琛?`node server.js`銆乣npm start` 鎴栦竴娆℃€?shell 鍛戒护鏃讹紝鑷洿鏂颁細瀹屾垚鏂囦欢鏇存柊骞跺仠姝㈡棫鏈嶅姟锛屼絾涓嶄細鍑┖鍒涘缓鏂扮殑 Node 杩涚▼锛涜繖鏃堕渶瑕佸湪閮ㄧ讲鏈洪噸鏂版墽琛屽惎鍔ㄥ懡浠ゃ€?
- 鏈 public 鍙戝竷鎶?`package.json` 鐗堟湰鍗囧埌 `0.1.1`锛岄珮浜庡綋鍓?private 宸ヤ綔鍖虹殑 `0.1.0`锛屼究浜庣敤鏃?public clone 娴嬭瘯鈥滃彂鐜版洿鏂?-> 鎷夊彇 -> 閲嶅惎 -> 鐗堟湰鍗囬珮鈥濈殑瀹屾暣閾捐矾銆?
- 鏈 public PWA shell cache 鍚屾鍗囧埌 `codex-mobile-shell-v12`锛屽畨瑁呭埌涓诲睆骞曠殑娴忚鍣ㄥ湪 service worker 婵€娲诲悗浼氶噸鏂板姞杞芥柊鐨?HTML銆丆SS 鍜?JavaScript 璧勬簮銆?

### Which Restart Is Needed After Changes

Use this table after pulling updates:

| Changed area | Required action |
| --- | --- |
| `public/index.html`, `public/app.js`, `public/styles.css` only | Refresh the browser tab. The Node server serves these files from disk. |
| `server.js` | Restart Mobile Web. |
| `codex-app-server-mux.js` | Fully quit Desktop and launch once with the force-restart mux option. |
| `start-codex-desktop-shared.ps1` or shim files | Fully quit Desktop, then relaunch through the updated shared launcher. |
| Windows startup scripts | Re-run `install-codex-mobile-web-startup.ps1` so the Scheduled Task points at the current launcher. |
| macOS `.sh` launcher files | Rerun `npm run check:macos`, then relaunch through the updated script. |

Windows mux replacement:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start-codex-desktop-shared.ps1 -ForceRestartMux
```

Mobile Web restart on Windows:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start-codex-mobile-web.ps1 -HostAddress 0.0.0.0 -Port 8787 -RequireSharedAppServer
```

## App-Server Bridge Design

Desktop live sync depends on making Codex Desktop and Mobile Web talk to the same `codex app-server` process.

The bridge is implemented by `codex-app-server-mux.js`:

1. Codex Desktop is launched with an app-server command override.
2. That override starts the mux process instead of starting `codex app-server` directly.
3. The mux starts the real `codex app-server` as a child process over stdio.
4. Codex Desktop stays connected to the mux over stdio.
5. The mux also opens a loopback JSONL TCP server for Mobile Web.
6. The mux writes an endpoint file under the Mobile Web runtime directory:

```text
<repo>/.runtime/app-server-mux/endpoint.json
```

7. Mobile Web detects that endpoint file and connects to the same mux-backed app-server stream.

The mux must keep stdout clean because stdout is the Desktop app-server protocol channel. Diagnostics are written to the mux log file instead.

When `CODEX_MUX_KEEP_ALIVE=1`, the mux keeps the real app-server and TCP endpoint alive after the Desktop stdio client disconnects. A later Desktop launch through the same wrapper connects back to the existing mux instead of starting a second app-server.

The mux also proxies app-server requests such as command, file-change, and permission approvals. This allows Mobile Web to display approval cards and answer `鍏佽涓€娆, `鏈細璇濆厑璁竊, or `鎷掔粷` without creating a separate app-server stream.

The mux keeps a bounded notification replay buffer. Mobile Web receives buffered `turn/*`, `item/*`, `thread/*`, and rate-limit notifications after reconnecting, while Desktop notification replay is disabled by default to avoid rolling back Desktop's already-loaded durable thread view. Unresolved approval/server requests are replayed to both Desktop and Mobile Web.

## Windows Desktop Live Sync

Status: implemented and verified.

Codex Desktop normally starts its own `codex app-server` over stdio. If Mobile Web starts a separate app-server, both clients can read durable `.codex` state, but live UI streams will not fully converge.

For live sync on Windows, use the optional mux launcher:

1. Fully quit Codex Desktop.
2. Start Desktop through the shared launcher:

```powershell
cd C:\path\to\codex-mobile-web
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start-codex-desktop-shared.ps1
```

3. Start or reconnect Mobile Web.

The launcher sets `CODEX_CLI_PATH` only for the Desktop process it starts. It builds `codex-app-server-mux.exe` from `codex-app-server-mux-shim.cs` when needed, because Windows Codex Desktop expects `CODEX_CLI_PATH` to point to a real `.exe`.

By default, the launcher sets `CODEX_MUX_KEEP_ALIVE=1`. If Desktop is fully quit, the mux and real app-server should remain alive so Mobile Web can continue using the same stream. Starting Desktop again through the launcher attaches the new Desktop stdio session to the existing mux.

The shared mux also starts the real app-server with `-c stream_idle_timeout_ms=900000` by default. Override it with `-StreamIdleTimeoutMs`, or pass `0` to skip adding this mux-level config:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start-codex-desktop-shared.ps1 -StreamIdleTimeoutMs 1200000
```

Because keep-alive deliberately preserves the mux process, normal Desktop restarts do not reload changed mux code. After updating the bridge code, fully quit Desktop and start it once with:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start-codex-desktop-shared.ps1 -ForceRestartMux
```

This stops the mux PID recorded in the endpoint file before launching Desktop, so the next Desktop session creates a fresh mux from the current files.

The mux writes its endpoint file here:

```text
<repo>\.runtime\app-server-mux\endpoint.json
```

Mobile Web auto-detects that endpoint. If Mobile Web was already running before the mux was available, restart Mobile Web or call:

```text
POST /api/app-server/reconnect
```

For strict shared-stream operation, start Mobile Web with managed fallback disabled:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start-codex-mobile-web.ps1 -HostAddress 0.0.0.0 -Port 8787 -RequireSharedAppServer
```

In this mode, if the shared mux endpoint is unavailable, Mobile Web reports the error instead of starting a separate app-server and creating a divergent stream.

## macOS Desktop Live Sync

Status: launcher scripts are included, but full Desktop live-sync verification still needs to pass on a real Mac/Codex Desktop build.

Standalone Mobile Web can run on macOS. The bridge core, `codex-app-server-mux.js`, is Node.js and portable. The macOS launcher uses `CODEX_CLI_PATH` to make Codex Desktop start `codex-app-server-mux-macos.sh`, which then execs the Node mux without writing anything to the app-server protocol stdout.

Current limitations:

- `start-codex-desktop-shared.ps1` is Windows-specific.
- `codex-app-server-mux-shim.cs` builds a Windows `.exe`.
- macOS shell-wrapper launch is implemented, but should be treated as unverified until the checklist below passes.
- If a future Codex Desktop build rejects a shell script as `CODEX_CLI_PATH`, add a tiny native macOS executable shim that execs the same mux command.

### macOS Bridge Start

For the easiest path, use the one-command launcher. It quits and relaunches Codex Desktop through the mux, starts Mobile Web in the background, and picks the first free non-reserved port from `8789` through `8899`. Port `8797` is reserved by default so it will not be selected automatically when another local Agent web service uses that port:

```bash
cd /path/to/codex-mobile-web
./start-codex-shared-mobile-macos.sh
```

The script prints the local URL, phone URL, access key file, and log paths. To force a specific port:

```bash
./start-codex-shared-mobile-macos.sh --port 8789
```

To adjust the reserved-port list:

```bash
CODEX_MOBILE_RESERVED_PORTS=8797,8787 ./start-codex-shared-mobile-macos.sh
./start-codex-shared-mobile-macos.sh --reserved-ports 8797,8787
```

If you intentionally want auto mode to consider every port in the range, disable the reserved list:

```bash
./start-codex-shared-mobile-macos.sh --no-reserved-ports
```

The manual steps below are useful when diagnosing the Desktop bridge.

1. Fully quit Codex Desktop.
2. Validate the launcher environment:

```bash
cd /path/to/codex-mobile-web
npm run check
npm run check:macos
./start-codex-desktop-shared-macos.sh --print-only
```

3. Start Codex Desktop through the shared launcher:

```bash
./start-codex-desktop-shared-macos.sh
```

If Codex is still running, the launcher exits instead of attaching to the wrong process. You can ask it to quit Codex first:

```bash
./start-codex-desktop-shared-macos.sh --force-quit
```

4. Start Mobile Web in another terminal:

```bash
./start-codex-mobile-web-macos.sh --host 0.0.0.0 --port 8787
```

Useful launcher overrides:

- `--app /Applications/Codex.app`
- `--desktop-exe /Applications/Codex.app/Contents/MacOS/Codex`
- `--codex "$(command -v codex)"`
- `--node "$(command -v node)"`
- `--codex-home "$HOME/.codex"`
- `--mux-wrapper "$PWD/codex-app-server-mux-macos.sh"`
- `--stream-idle-timeout-ms 900000`

The launcher sets:

- `CODEX_HOME`
- `CODEX_CLI_PATH`
- `CODEX_MUX_SCRIPT_PATH`
- `CODEX_MUX_CODEX_EXE`
- `CODEX_MUX_NODE_EXE`
- `CODEX_MUX_KEEP_ALIVE=1`
- `CODEX_MUX_STREAM_IDLE_TIMEOUT_MS=900000`

It launches `/Applications/Codex.app/Contents/MacOS/Codex` directly so the environment is inherited.

### macOS Bridge Verification Checklist

After launching Desktop with the shared launcher:

1. Confirm the mux endpoint file exists:

```bash
cat ./.runtime/app-server-mux/endpoint.json
```

Expected shape:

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

2. Confirm the mux log exists and does not show fatal startup errors:

```bash
tail -100 ./.runtime/app-server-mux/mux.log
```

3. Start Mobile Web:

```bash
cd /path/to/codex-mobile-web
export CODEX_HOME="$HOME/.codex"
export CODEX_MOBILE_HOST="0.0.0.0"
export CODEX_MOBILE_PORT="8787"
export CODEX_MOBILE_REQUIRE_SHARED_APP_SERVER=1
npm start
```

4. Open `/api/status` through the authenticated UI and verify the transport is `external-jsonl-tcp`.

5. Start a test turn from Desktop and watch Mobile Web receive live updates.

6. Send a mid-turn message from Mobile Web and verify Desktop shows the user message and subsequent Codex output in the same active turn.

7. Quit Desktop and confirm the mux/app-server remain alive when `CODEX_MUX_KEEP_ALIVE=1`.

8. Relaunch Desktop through the wrapper and verify it reconnects to the existing mux endpoint rather than starting a second app-server.

Until this checklist passes on a real Mac, macOS Desktop live sync should be treated as unverified.

### Standalone Mux On macOS

A Mac user can still try standalone mux mode for Mobile Web only:

```bash
cd /path/to/codex-mobile-web
export CODEX_HOME="$HOME/.codex"
export CODEX_MUX_STANDALONE=1
node codex-app-server-mux.js
```

Then start Mobile Web in another terminal:

```bash
cd /path/to/codex-mobile-web
export CODEX_HOME="$HOME/.codex"
export CODEX_MOBILE_HOST="0.0.0.0"
export CODEX_MOBILE_PORT="8787"
npm start
```

This can let Mobile Web connect to the mux endpoint, but it does not by itself make Codex Desktop share that mux.

## ntfy Notifications

ntfy is the supported external notification path. Install the ntfy Android app, subscribe to a private topic name, then configure Mobile Web to publish to that topic.

Create `<repo>/.runtime/notify.json`:

```json
{
  "type": "ntfy",
  "ntfyUrl": "https://ntfy.sh/REPLACE_WITH_PRIVATE_TOPIC"
}
```

For a self-hosted ntfy server, use:

```json
{
  "type": "ntfy",
  "ntfyServer": "https://ntfy.example.com",
  "ntfyTopic": "REPLACE_WITH_PRIVATE_TOPIC",
  "ntfyToken": "REPLACE_WITH_ACCESS_TOKEN"
}
```

Optional fields:

- `ntfyPriority`: ntfy priority value, such as `default`, `high`, or `urgent`.
- `ntfyTags`: comma-separated ntfy tags.
- `ntfyAuthorization`: raw `Authorization` header value, if you do not want to use `ntfyToken`.
- `ntfyClick`: set to `false` to omit the ntfy `Click` header.

Notification behavior:

- Turn-completed notification title: `<thread-title>`.
- Turn-completed notification body includes a short completion detail and an `Open Mobile Web` link.
- ntfy notifications are also sent for actionable approval/input requests such as command approval, file-change approval, permission approval, and user input requests.
- Permission approval notification title is the requested permission text, such as `请求网络权限`.
- Turn-completed notifications bind `turn/started` metadata by turn id, then reuse that thread id and title on `turn/completed`.

Test from the computer:

```powershell
$key = Get-Content .\.runtime\access_key
Invoke-RestMethod -Uri https://127.0.0.1:8787/api/notify/test -Method Post -Headers @{"x-codex-mobile-key"=$key} -Body "{}" -ContentType "application/json" -SkipCertificateCheck
```
## Useful Environment Variables

| Variable | Purpose |
| --- | --- |
| `CODEX_HOME` | Codex state directory. Defaults to user home `.codex` in `server.js` and `codex-app-server-mux.js`. |
| `CODEX_MOBILE_RUNTIME_DIR` | Mobile Web runtime directory. Defaults to `<repo>/.runtime`; stores access keys, logs, uploads, npm cache, ntfy files, and mux runtime files. |
| `CODEX_MOBILE_HOST` | Web server bind host. Use `0.0.0.0` for phone access. |
| `CODEX_MOBILE_PORT` | Web server port, default `8787`. |
| `CODEX_MOBILE_HTTPS` | Serve Mobile Web over HTTPS when set to `1`, `true`, `yes`, or `on`. |
| `CODEX_MOBILE_HTTPS_PFX_FILE` | HTTPS PFX certificate path. Defaults to `<repo>/.runtime/https/codex-mobile-web.pfx`. |
| `CODEX_MOBILE_HTTPS_PASSPHRASE_FILE` | HTTPS PFX/key passphrase file. Defaults to `<repo>/.runtime/https/codex-mobile-web.pfx.pass`. |
| `CODEX_MOBILE_HTTPS_CERT_FILE` | Optional PEM certificate path when not using PFX. |
| `CODEX_MOBILE_HTTPS_KEY_FILE` | Optional PEM private key path when not using PFX. |
| `CODEX_MOBILE_HTTPS_CA_CERT_FILE` | Public local CA certificate exposed at `/cert/ca.cer` when present. Defaults to `<repo>/.runtime/https/codex-mobile-local-ca.cer`. |
| `CODEX_MOBILE_NOTIFY_CONFIG_FILE` | ntfy notification config file. Defaults to `<repo>/.runtime/notify.json`. |
| `CODEX_MOBILE_NOTIFY_BASE_URL` | Optional Mobile Web base URL included in ntfy messages, without access key. |
| `CODEX_MOBILE_NOTIFY_DISABLED` | Disable ntfy notifications when set to `1`, `true`, `yes`, or `on`. |
| `CODEX_MOBILE_NOTIFY_RECOVERY_WINDOW_MS` | Recent completed-turn recovery window for missed app-server events. Defaults to 15 minutes. |
| `CODEX_MOBILE_NTFY_URL` | Full ntfy topic URL, for example `https://ntfy.sh/private-topic`. |
| `CODEX_MOBILE_NTFY_SERVER` | ntfy server base URL used with `CODEX_MOBILE_NTFY_TOPIC`. |
| `CODEX_MOBILE_NTFY_TOPIC` | ntfy topic name used with `CODEX_MOBILE_NTFY_SERVER`. |
| `CODEX_MOBILE_NTFY_TOKEN` | Optional ntfy bearer token. |
| `CODEX_MOBILE_NTFY_AUTHORIZATION` | Optional raw ntfy `Authorization` header value. |
| `CODEX_MOBILE_NTFY_PRIORITY` | Optional ntfy priority header. |
| `CODEX_MOBILE_NTFY_TAGS` | Optional comma-separated ntfy tags. |
| `CODEX_MOBILE_RESERVED_PORTS` | Comma-separated ports skipped by `start-codex-shared-mobile-macos.sh` auto mode, default `8797`. Use this when other local Agent web apps reserve fixed ports. |
| `CODEX_MOBILE_CODEX_EXE` | Codex CLI executable path/name. |
| `CODEX_MOBILE_NODE_EXE` | Node.js executable path/name. Windows launchers also accept `-NodeExe`; Node.js `>=22` is required. |
| `CODEX_MOBILE_CONNECT_URL` | Optional base URL encoded into the `/connect` QR code, useful when auto-detected LAN IP is not the phone route. |
| `CODEX_MOBILE_DISABLE_UPDATE_CHECK` | Disable startup/browser Git update checks when set to `1`, `true`, `yes`, or `on`. |
| `CODEX_MOBILE_UPDATE_REMOTE` | Git remote used by the self-update check, default `origin`. |
| `CODEX_MOBILE_UPDATE_BRANCH` | Git branch used by the self-update check, default `main`. |
| `CODEX_MOBILE_UPDATE_CHECK_TIMEOUT_MS` | Timeout for update-check Git commands, default `15000`. |
| `CODEX_MOBILE_UPDATE_APPLY_TIMEOUT_MS` | Timeout for the fast-forward update command, default `120000`. |
| `CODEX_MOBILE_KEY` | Inline web access key. |
| `CODEX_MOBILE_KEY_FILE` | Custom access-key file path. |
| `CODEX_MOBILE_DISABLE_AUTH` | Disable auth when set to `1`, `true`, `yes`, or `on`. |
| `CODEX_MOBILE_UPLOAD_DIR` | Upload storage directory. |
| `CODEX_MOBILE_MAX_UPLOAD_BYTES` | Max total upload bytes per message. |
| `CODEX_MOBILE_MAX_UPLOAD_FILES` | Max files per message. |
| `CODEX_MOBILE_THREAD_TURNS` | Number of recent turns returned to the phone when Mobile Web falls back to `thread/turns/list`, default `12`. |
| `CODEX_MOBILE_FULL_THREAD_TURNS` | Number of turns returned after normal-size sessions are fully read with `thread/read`, default `80`, capped at `200`. |
| `CODEX_MOBILE_ROLLOUT_CONTEXT_BYTES` | Tail bytes read from a thread rollout to recover inherited turn runtime settings, default `4194304`. |
| `CODEX_MOBILE_ROLLOUT_WARNING_BYTES` | Rollout JSONL size threshold for UI warnings and the continuation action, default `209715200` (`200MB`). |
| `CODEX_MOBILE_THREAD_DETAIL_ROLLOUT_MAX_BYTES` | Rollout JSONL size threshold where Mobile Web skips expensive full `thread/read` detail RPCs and uses bounded `thread/turns/list` first, default `33554432` (`32MB`). This is intentionally lower than the `200MB` warning threshold so large sessions can still open quickly without showing a warning. |
| `CODEX_MOBILE_CONTINUATION_BOOTSTRAP_CHARS` | Max characters in the rollout continuation bootstrap message, default `120000`. |
| `CODEX_MOBILE_CONTINUATION_RECENT_TURNS` | Recent source turns summarized into the continuation bootstrap, default `12`, capped at `30`. |
| `CODEX_MOBILE_CONTINUATION_HANDOFF_TIMEOUT_MS` | How long Mobile Web waits for the source thread to write its continuation handoff file before creating the new thread, default `240000`. |
| `CODEX_MOBILE_CONTINUATION_LATE_HANDOFF_TIMEOUT_MS` | Extra background wait when the first handoff wait expires but the source thread may still be writing, default `600000`. |
| `CODEX_MOBILE_CONTINUATION_REUSE_HANDOFF_MS` | How long a recent source-thread handoff file may be reused when retrying continuation, default `1800000` (`30 minutes`). |
| `CODEX_MOBILE_CONTINUATION_HANDOFF_MIN_CHARS` | Minimum source handoff file length accepted as complete, default `400`. |
| `CODEX_MOBILE_CONTINUATION_HANDOFF_TURN_COMPLETION_TIMEOUT_MS` | Extra wait for the source handoff turn to report a completed status after the handoff file is written, default `60000`. |
| `CODEX_MOBILE_CONTINUATION_JOB_TTL_MS` | How long finished continuation jobs stay queryable for the mobile UI, default `1800000` (`30 minutes`). |
| `CODEX_MOBILE_CONTINUATION_JOB_MAX` | Maximum continuation jobs retained in memory, default `50`. |
| `CODEX_MOBILE_CONTINUATION_LINEAGE_MAX_DEPTH` | Maximum previous continuation links included in a new bootstrap, default `2`, capped at `5`. |
| `CODEX_MOBILE_CONTINUATION_LINEAGE_MAX_CHARS` | Maximum characters used for lineage instructions and handoff excerpts inside a bootstrap, default `30000`. |
| `CODEX_MOBILE_MESSAGE_DEDUPE_WINDOW_MS` | Time window for treating repeated message submissions as the same request, default `90000`. Requests with `clientSubmissionId` are deduped by id; legacy requests without it fall back to content fingerprinting. |
| `CODEX_MOBILE_MESSAGE_DEDUPE_MAX` | Maximum number of recent message submissions kept in the dedupe cache, default `300`. |
| `CODEX_MOBILE_MUX_REPLAY_NOTIFICATION_LIMIT` | Maximum buffered mux notifications requested by Mobile Web on reconnect, default `200`; unresolved approval/server requests are still replayed separately. |
| `CODEX_MOBILE_MUX_ENDPOINT_FILE` | Custom mux endpoint file path. |
| `CODEX_MOBILE_APP_SERVER_WS` | External app-server WebSocket endpoint. |
| `CODEX_MOBILE_APP_SERVER_TCP` | External app-server JSONL TCP endpoint. |
| `CODEX_MOBILE_REQUIRE_SHARED_APP_SERVER` | When `1`, Mobile Web must connect to an external/shared app-server endpoint and must not fall back to a managed child. |
| `CODEX_CLI_PATH` | Desktop-side override used to make Codex Desktop launch the mux instead of the normal Codex CLI/app-server command. Windows path must be a real `.exe`; macOS behavior is unverified. |
| `CODEX_MUX_SCRIPT_PATH` | Path to `codex-app-server-mux.js` for shim/wrapper launchers. |
| `CODEX_MUX_CODEX_EXE` | Real Codex CLI executable used by the mux to start the real app-server. |
| `CODEX_MUX_NODE_EXE` | Optional explicit Node executable for shim/wrapper launchers. |
| `CODEX_MUX_STANDALONE` | Start mux without attaching stdin/stdout Desktop client when set to `1`, useful for Mobile Web-only mux testing. |
| `CODEX_MUX_KEEP_ALIVE` | Keep mux and real app-server alive after Desktop stdio disconnects; Desktop relaunches can attach back to the existing mux. |
| `CODEX_MUX_ENDPOINT_FILE` | Custom mux endpoint file path. |
| `CODEX_MUX_CODEX_ARGS` | Override real Codex app-server arguments. When unset, Desktop-supplied arguments are passed through, otherwise the mux falls back to `app-server --analytics-default-enabled`. |
| `CODEX_MUX_STREAM_IDLE_TIMEOUT_MS` | App-server `stream_idle_timeout_ms` config appended by the mux as `-c stream_idle_timeout_ms=<ms>`, default `900000`; set to `0` to skip adding it. |
| `CODEX_MUX_REPLAY_BUFFER_LIMIT` | Maximum buffered app-server notifications for Mobile Web reconnect replay, default `1200`. |
| `CODEX_MUX_REPLAY_BUFFER_MAX_AGE_MS` | Maximum replay-buffer age in milliseconds, default `1800000` (30 minutes). |
| `CODEX_MUX_REPLAY_DESKTOP_NOTIFICATIONS` | Controls Desktop historical notification replay. Default is enabled (`1`); set to `0` to disable Desktop replay during reconnect diagnostics. |

`start-codex-desktop-shared.ps1 -ForceRestartMux` is a launcher option, not an environment variable. It is intended for bridge updates where an existing keep-alive mux must be replaced.

## Troubleshooting

### Mobile Web Shows `Loading thread`

1. Confirm the web server is reachable.
2. Confirm `/api/status` reports `ready=true`.
3. If strict shared-stream mode is enabled, check that the mux endpoint file exists:

```text
<repo>\.runtime\app-server-mux\endpoint.json
```

4. If the endpoint points to an old mux after code changes, fully quit Desktop and use `-ForceRestartMux`.
5. If only one browser tab is stale after a frontend update, refresh that tab. Static files are read from disk and do not require a Node restart.

### Desktop Does Not See Mobile Web Messages

- Desktop must be launched through the shared launcher. A normal Desktop launch starts its own stdio app-server and will not share the same live stream.
- Mobile Web status should show an external/shared transport such as `external-jsonl-tcp`.
- If Desktop was offline while Mobile Web continued, future reconnect replay depends on the mux replay buffer. Events older than `CODEX_MUX_REPLAY_BUFFER_MAX_AGE_MS` or beyond `CODEX_MUX_REPLAY_BUFFER_LIMIT` may not replay from mux memory.
- If Desktop loads complete history and then visually rolls back, temporarily set `CODEX_MUX_REPLAY_DESKTOP_NOTIFICATIONS=0` and compare behavior with Desktop replay disabled.

### Approval Cards Do Not Appear

- Approval cards require the shared mux path because approvals are server requests on the app-server stream.
- Confirm the endpoint capabilities include `serverRequestProxy: true`.
- If Mobile Web is connected to a managed child app-server instead of mux, approvals for the Desktop stream will not appear in Mobile Web.

### iOS Returns To A Blank Or Black Page

- Refresh the page first to ensure the latest frontend files are loaded.
- Current public builds keep full-screen Home Screen `standalone` mode because that is the intended mobile experience. The manifest includes a stable app id and launch-handler hints, but iOS/WebKit can still create separate PWA scenes in some system-return paths.
- Entry recovery overlays are not shown. If iOS creates a separate black PWA scene, switch back to the original working scene or close the black scene from the app switcher; the page does not try to refresh the already-good original scene as a workaround.
- The app runs multiple foreground recovery passes after `visibilitychange`, `pageshow`, and `focus`, but iOS browser compositing can still be device/browser-version dependent.
- If the page is visually blank but the server is alive, switch away and back once; then check whether the issue reproduces after a full page refresh.

## Safety Notes

- Do not commit `.codex`, `.runtime`, access keys, uploaded files, logs, or local binaries.
- Do not bind to `0.0.0.0` on an untrusted network unless auth is enabled and the network exposure is intentional.
- Do not expose this server directly to the public internet.
- Do not patch a system Codex Desktop installation. Use reversible launchers or environment variables.
- Treat uploaded files as local runtime data; non-image uploads are referenced by absolute local path.

## For Codex Agents Working In This Repo

When a user asks you to operate this repository after cloning it:

1. Read `README.md` first.
2. Check the platform with `uname -a` on macOS/Linux or `$PSVersionTable` / `Get-ComputerInfo` on Windows.
3. Check Node and Codex:

```bash
node --version
codex --version
```

4. Run:

```bash
npm run check
```

5. Start with the platform-specific command above.
6. If the user asks for Desktop live sync:
   - On Windows, use `start-codex-desktop-shared.ps1` after fully quitting Codex Desktop.
   - On macOS, use `start-codex-desktop-shared-macos.sh` and state that the Desktop bridge is not verified until the checklist passes on a real Mac.

Record durable setup facts in `.agent-context/HANDOFF.md` if this repo is being modified.
