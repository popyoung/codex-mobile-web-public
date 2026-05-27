"use strict";

const assert = require("node:assert/strict");
const { spawnSync } = require("node:child_process");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { test } = require("node:test");

const root = path.resolve(__dirname, "..");
const desktopSharedPs1 = fs.readFileSync(path.join(root, "start-codex-desktop-shared.ps1"), "utf8");
const desktopSharedProxyPs1 = fs.readFileSync(path.join(root, "start-codex-desktop-shared-proxy.ps1"), "utf8");
const restartPs1 = fs.readFileSync(path.join(root, "restart-codex-mobile-shared-chain.ps1"), "utf8");

test("desktop shared launcher keeps mux artifacts under runtime and can start local ntfy", () => {
  assert.match(desktopSharedPs1, /\[string\]\$CodexBundledCliExe/);
  assert.match(desktopSharedPs1, /\[switch\]\$SkipNtfy/);
  assert.match(desktopSharedPs1, /Join-Path \$runtimeRoot "codex-app-server-mux\.exe"/);
  assert.match(desktopSharedPs1, /function Sync-CodexBundledCli/);
  assert.match(desktopSharedPs1, /Join-Path \$package\.InstallLocation "app\\resources\\codex\.exe"/);
  assert.doesNotMatch(desktopSharedPs1, /\$RealCodexExe = "codex"/);
  assert.match(desktopSharedPs1, /function Test-LocalNtfyNotificationConfig/);
  assert.match(desktopSharedPs1, /CODEX_MOBILE_NOTIFY_CONFIG_FILE/);
  assert.match(desktopSharedPs1, /CODEX_MOBILE_NTFY_URL/);
  assert.match(desktopSharedPs1, /Join-Path \$RuntimeRoot "ntfy\\start-ntfy-server\.ps1"/);
  assert.match(desktopSharedPs1, /Start-LocalNtfyIfConfigured -RuntimeRoot \$runtimeRoot/);
});

test("desktop shared launcher syncs bundled CLI only when needed", () => {
  const tempRoot = fs.mkdtempSync(path.join(os.tmpdir(), "codex-shared-cli-"));
  try {
    const runtimeRoot = path.join(tempRoot, "runtime");
    const desktopAppDir = path.join(tempRoot, "desktop", "app");
    const resourcesDir = path.join(desktopAppDir, "resources");
    fs.mkdirSync(resourcesDir, { recursive: true });

    const desktopExe = path.join(desktopAppDir, "Codex.exe");
    const bundledCli = path.join(resourcesDir, "codex.exe");
    const muxCommand = path.join(tempRoot, "mux.ps1");
    const muxScript = path.join(root, "codex-app-server-mux.js");
    fs.writeFileSync(desktopExe, "desktop");
    fs.writeFileSync(bundledCli, "bundled cli v1");
    fs.writeFileSync(muxCommand, "# mux");

    const runLauncher = () => spawnSync("powershell.exe", [
      "-NoProfile",
      "-ExecutionPolicy",
      "Bypass",
      "-File",
      path.join(root, "start-codex-desktop-shared.ps1"),
      "-PrintOnly",
      "-CodexDesktopExe",
      desktopExe,
      "-CodexBundledCliExe",
      bundledCli,
      "-MuxCommand",
      muxCommand,
      "-MuxScript",
      muxScript,
    ], {
      cwd: root,
      env: { ...process.env, CODEX_MOBILE_RUNTIME_DIR: runtimeRoot },
      encoding: "utf8",
    });

    const first = runLauncher();
    assert.equal(first.status, 0, first.stderr || first.stdout);
    const runtimeCli = path.join(runtimeRoot, "codex.exe");
    assert.equal(fs.readFileSync(runtimeCli, "utf8"), "bundled cli v1");
    assert.match(first.stdout, new RegExp(`CODEX_MUX_CODEX_EXE=${runtimeCli.replace(/[\\^$.*+?()[\]{}|]/g, "\\$&")}`));

    const firstMtime = fs.statSync(runtimeCli).mtimeMs;
    const second = runLauncher();
    assert.equal(second.status, 0, second.stderr || second.stdout);
    assert.equal(fs.statSync(runtimeCli).mtimeMs, firstMtime);

    fs.writeFileSync(bundledCli, "bundled cli v2 with a different size");
    const third = runLauncher();
    assert.equal(third.status, 0, third.stderr || third.stdout);
    assert.equal(fs.readFileSync(runtimeCli, "utf8"), "bundled cli v2 with a different size");
  } finally {
    fs.rmSync(tempRoot, { recursive: true, force: true });
  }
});

test("desktop proxy wrapper keeps the shared launcher unchanged and uses temporary user env", () => {
  assert.doesNotMatch(desktopSharedPs1, /HTTP_PROXY|HTTPS_PROXY|ALL_PROXY|Resolve-DesktopProxySettings/);
  assert.match(desktopSharedProxyPs1, /start-codex-desktop-shared\.ps1/);
  assert.match(desktopSharedProxyPs1, /\[string\]\$ProxyUrl/);
  assert.match(desktopSharedProxyPs1, /\[switch\]\$StartMobileWeb/);
  assert.match(desktopSharedProxyPs1, /Read-LocalRuntimeConfig/);
  assert.match(desktopSharedProxyPs1, /Get-ConfigValue -Config \$config -Name "proxyUrl"/);
  assert.match(desktopSharedProxyPs1, /Invoke-WebRequest -Uri \$TestUrl -Proxy \$ProxyUrl/);
  assert.match(desktopSharedProxyPs1, /Proxy is not ready/);
  assert.match(desktopSharedProxyPs1, /"HTTP_PROXY"/);
  assert.match(desktopSharedProxyPs1, /"HTTPS_PROXY"/);
  assert.match(desktopSharedProxyPs1, /if \(\$Settings\.SetAllProxy\)/);
  assert.match(desktopSharedProxyPs1, /"NO_PROXY"/);
  assert.match(desktopSharedProxyPs1, /reg\.exe add "HKCU\\Environment" \/v \$Name \/t REG_SZ \/d \$Value \/f/);
  assert.doesNotMatch(desktopSharedProxyPs1, /Restore-TemporaryProxyUserEnvironment/);
  assert.match(desktopSharedProxyPs1, /\[string\]\$WorkerStateFile/);
  assert.match(desktopSharedProxyPs1, /Invoke-SharedProxyWorker -StateFile \$WorkerStateFile/);
  assert.match(desktopSharedProxyPs1, /Start-Process/);
  assert.match(desktopSharedProxyPs1, /-FilePath "powershell\.exe"/);
  assert.match(desktopSharedProxyPs1, /"-WorkerStateFile", \$stateFile/);
  assert.match(desktopSharedProxyPs1, /-WindowStyle Hidden/);
  assert.match(desktopSharedProxyPs1, /Codex Desktop shared launcher is running in a hidden worker/);
  assert.match(desktopSharedProxyPs1, /Temporary proxy environment will be deleted by the hidden worker/);
  assert.match(desktopSharedProxyPs1, /start-codex-mobile-web\.ps1/);
  assert.match(desktopSharedProxyPs1, /& \$sharedLauncher @sharedArgs/);
  assert.match(desktopSharedProxyPs1, /function Test-MuxEndpointReady/);
  assert.match(desktopSharedProxyPs1, /Get-Content -LiteralPath \$EndpointFile -Raw \| ConvertFrom-Json/);
  assert.match(desktopSharedProxyPs1, /Get-Process -Id \$pidValue -ErrorAction SilentlyContinue/);
  assert.match(desktopSharedProxyPs1, /reg\.exe delete "HKCU\\Environment" \/v \$Name \/f/);
  assert.match(desktopSharedProxyPs1, /RequireSharedAppServer = \$true/);
  assert.match(desktopSharedProxyPs1, /Start-MobileWebIfRequested/);
  assert.ok(
    desktopSharedProxyPs1.indexOf("Remove-Item -LiteralPath $StateFile") <
      desktopSharedProxyPs1.indexOf("Start-MobileWebIfRequested -State $state"),
  );
  assert.match(desktopSharedProxyPs1, /if \(\$sharedLauncherSucceeded -and \$endpointReady\)/);
  assert.match(desktopSharedProxyPs1, /Mobile Web will start in shared app-server mode after mux endpoint is ready/);
  assert.doesNotMatch(desktopSharedProxyPs1, /EnsureStandaloneMux/);
});

test("shared-chain restart targets the runtime mux executable", () => {
  assert.match(restartPs1, /Join-Path \$RuntimeRoot "codex-app-server-mux\.exe"/);
  assert.doesNotMatch(restartPs1, /Join-Path \$WorkspacePath "codex-app-server-mux\.exe"/);
});

test("shared-chain restart can fall back when process command-line enumeration is blocked", () => {
  assert.match(restartPs1, /\[int\]\$CurrentNodePid = 0/);
  assert.match(restartPs1, /function Get-FallbackTargetProcesses/);
  assert.match(restartPs1, /Get-CimInstance Win32_Process -ErrorAction Stop/);
  assert.match(restartPs1, /Falling back to explicit process ids/);
  assert.match(restartPs1, /New-ProcessTarget -ProcessId \$CurrentNodePid/);
  assert.match(restartPs1, /Scheduled task '\$TaskName' was not found; relying on the existing launcher or manual start/);
});
