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
const muxShimCs = fs.readFileSync(path.join(root, "codex-app-server-mux-shim.cs"), "utf8");

test("desktop shared launcher keeps mux artifacts under runtime and can start local ntfy", () => {
  assert.match(desktopSharedPs1, /\[string\]\$CodexBundledCliExe/);
  assert.match(desktopSharedPs1, /\[string\]\$CodexSandboxSetupExe/);
  assert.doesNotMatch(desktopSharedPs1, /\[string\]\$CodexUserBinRoot/);
  assert.match(desktopSharedPs1, /\[switch\]\$SkipNtfy/);
  assert.match(desktopSharedPs1, /Join-Path \$runtimeRoot "codex-app-server-mux\.exe"/);
  assert.doesNotMatch(desktopSharedPs1, /function Find-CodexUserBinCli/);
  assert.match(desktopSharedPs1, /function Test-SandboxSetupLaunchBlocked/);
  assert.match(desktopSharedPs1, /function Resolve-CodexSandboxSetupPath/);
  assert.match(desktopSharedPs1, /OpenAI\\Codex\\bin\\codex-windows-sandbox-setup\.exe/);
  assert.match(desktopSharedPs1, /function Sync-CodexCliRuntime/);
  assert.match(desktopSharedPs1, /function Write-MuxRealCodexPathFile/);
  assert.match(desktopSharedPs1, /codex-app-server-mux\.real-codex-path/);
  assert.match(desktopSharedPs1, /function Write-MuxProxyEnvironmentFile/);
  assert.match(desktopSharedPs1, /codex-app-server-mux\.proxy-env/);
  assert.ok(
    desktopSharedPs1.indexOf("if ($ForceRestartMux)") <
      desktopSharedPs1.indexOf("Ensure-MuxShim -SourcePath"),
  );
  assert.match(desktopSharedPs1, /Join-Path \$package\.InstallLocation "app\\resources\\codex\.exe"/);
  assert.doesNotMatch(desktopSharedPs1, /\$RealCodexExe = "codex"/);
  assert.doesNotMatch(desktopSharedPs1, /Repair-NodeReplCodexCliPath/);
  assert.match(desktopSharedPs1, /function Test-LocalNtfyNotificationConfig/);
  assert.match(desktopSharedPs1, /CODEX_MOBILE_NOTIFY_CONFIG_FILE/);
  assert.match(desktopSharedPs1, /CODEX_MOBILE_NTFY_URL/);
  assert.match(desktopSharedPs1, /Join-Path \$RuntimeRoot "ntfy\\start-ntfy-server\.ps1"/);
  assert.match(desktopSharedPs1, /Start-LocalNtfyIfConfigured -RuntimeRoot \$runtimeRoot/);
});

test("mux shim delegates non app-server CLI calls to the real Codex executable", () => {
  assert.match(muxShimCs, /private const string REAL_CODEX_PATH_FILE = "codex-app-server-mux\.real-codex-path"/);
  assert.match(muxShimCs, /private const string PROXY_ENV_FILE = "codex-app-server-mux\.proxy-env"/);
  assert.match(muxShimCs, /private static bool ShouldRunMux/);
  assert.match(muxShimCs, /private static bool UsesStdioListen/);
  assert.match(muxShimCs, /return !UsesStdioListen\(args\)/);
  assert.match(muxShimCs, /"--listen="/);
  assert.match(muxShimCs, /private static string ResolveRealCodexPath/);
  assert.match(muxShimCs, /Environment\.GetEnvironmentVariable\("CODEX_MUX_CODEX_EXE"\)/);
  assert.match(muxShimCs, /File\.ReadAllText\(sidecarPath, Encoding\.UTF8\)/);
  assert.ok(
    muxShimCs.indexOf("File.ReadAllText(sidecarPath, Encoding.UTF8)") <
      muxShimCs.indexOf('Environment.GetEnvironmentVariable("CODEX_MUX_CODEX_EXE")'),
  );
  assert.match(muxShimCs, /ApplyMuxChildEnvironmentFromSidecars\(\)/);
  assert.match(muxShimCs, /Environment\.SetEnvironmentVariable\(\s*"CODEX_MUX_CODEX_EXE"/);
  assert.match(muxShimCs, /private static void ApplyProxyEnvironmentFromSidecar/);
  assert.match(muxShimCs, /Environment\.SetEnvironmentVariable\(name, value, EnvironmentVariableTarget\.Process\)/);
  assert.match(muxShimCs, /return RunExecutable\(realCodexPath, args\)/);
  assert.match(muxShimCs, /Path\.Combine\(exeDir \?\? Environment\.CurrentDirectory, "\.\.", "codex-app-server-mux\.js"\)/);

  const passthroughBranch = muxShimCs.slice(
    muxShimCs.indexOf("if (!ShouldRunMux(args))"),
    muxShimCs.indexOf("string scriptPath = ResolveMuxScriptPath()"),
  );
  assert.doesNotMatch(passthroughBranch, /ApplyProxyEnvironmentFromSidecar/);
});

test("desktop shared launcher syncs bundled CLI runtime only when needed", () => {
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
    fs.writeFileSync(path.join(resourcesDir, "codex-command-runner.exe"), "runner v1");
    fs.writeFileSync(path.join(resourcesDir, "codex-windows-sandbox-setup.exe"), "sandbox v1");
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
    const runtimeCli = path.join(runtimeRoot, "codex-bin", "codex.exe");
    assert.equal(fs.readFileSync(runtimeCli, "utf8"), "bundled cli v1");
    assert.match(first.stdout, new RegExp(`CODEX_MUX_CODEX_EXE=${runtimeCli.replace(/[\\^$.*+?()[\]{}|]/g, "\\$&")}`));
    assert.equal(fs.readFileSync(path.join(runtimeRoot, "codex-bin", "codex-command-runner.exe"), "utf8"), "runner v1");
    assert.equal(fs.readFileSync(path.join(runtimeRoot, "codex-bin", "codex-windows-sandbox-setup.exe"), "utf8"), "sandbox v1");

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

test("desktop shared launcher can use an explicit real Codex executable without syncing runtime", () => {
  const tempRoot = fs.mkdtempSync(path.join(os.tmpdir(), "codex-shared-real-cli-"));
  try {
    const runtimeRoot = path.join(tempRoot, "runtime");
    const desktopAppDir = path.join(tempRoot, "desktop", "app");
    const realCliDir = path.join(tempRoot, "explicit-cli");
    fs.mkdirSync(desktopAppDir, { recursive: true });
    fs.mkdirSync(realCliDir, { recursive: true });

    const desktopExe = path.join(desktopAppDir, "Codex.exe");
    const muxCommand = path.join(tempRoot, "mux.ps1");
    const muxScript = path.join(root, "codex-app-server-mux.js");
    const selectedCli = path.join(realCliDir, "codex.exe");
    fs.writeFileSync(desktopExe, "desktop");
    fs.writeFileSync(muxCommand, "# mux");
    fs.writeFileSync(selectedCli, "explicit cli");

    const result = spawnSync("powershell.exe", [
      "-NoProfile",
      "-ExecutionPolicy",
      "Bypass",
      "-File",
      path.join(root, "start-codex-desktop-shared.ps1"),
      "-PrintOnly",
      "-CodexDesktopExe",
      desktopExe,
      "-RealCodexExe",
      selectedCli,
      "-MuxCommand",
      muxCommand,
      "-MuxScript",
      muxScript,
    ], {
      cwd: root,
      env: { ...process.env, CODEX_MOBILE_RUNTIME_DIR: runtimeRoot },
      encoding: "utf8",
    });

    assert.equal(result.status, 0, result.stderr || result.stdout);
    assert.match(result.stdout, new RegExp(`CODEX_MUX_CODEX_EXE=${selectedCli.replace(/[\\^$.*+?()[\]{}|]/g, "\\$&")}`));
    assert.equal(fs.existsSync(path.join(runtimeRoot, "codex-bin", "codex.exe")), false);
  } finally {
    fs.rmSync(tempRoot, { recursive: true, force: true });
  }
});

test("desktop shared launcher can override the copied sandbox setup helper", () => {
  const tempRoot = fs.mkdtempSync(path.join(os.tmpdir(), "codex-shared-setup-helper-"));
  try {
    const runtimeRoot = path.join(tempRoot, "runtime");
    const desktopAppDir = path.join(tempRoot, "desktop", "app");
    const resourcesDir = path.join(desktopAppDir, "resources");
    fs.mkdirSync(resourcesDir, { recursive: true });

    const desktopExe = path.join(desktopAppDir, "Codex.exe");
    const bundledCli = path.join(resourcesDir, "codex.exe");
    const overrideSetup = path.join(tempRoot, "codex-windows-sandbox-setup.exe");
    const muxCommand = path.join(tempRoot, "mux.ps1");
    const muxScript = path.join(root, "codex-app-server-mux.js");
    fs.writeFileSync(desktopExe, "desktop");
    fs.writeFileSync(bundledCli, "bundled cli");
    fs.writeFileSync(path.join(resourcesDir, "codex-command-runner.exe"), "runner");
    fs.writeFileSync(path.join(resourcesDir, "codex-windows-sandbox-setup.exe"), "bundled sandbox");
    fs.writeFileSync(overrideSetup, "override sandbox");
    fs.writeFileSync(muxCommand, "# mux");

    const result = spawnSync("powershell.exe", [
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
      "-CodexSandboxSetupExe",
      overrideSetup,
      "-MuxCommand",
      muxCommand,
      "-MuxScript",
      muxScript,
    ], {
      cwd: root,
      env: { ...process.env, CODEX_MOBILE_RUNTIME_DIR: runtimeRoot },
      encoding: "utf8",
    });

    assert.equal(result.status, 0, result.stderr || result.stdout);
    assert.equal(
      fs.readFileSync(path.join(runtimeRoot, "codex-bin", "codex-windows-sandbox-setup.exe"), "utf8"),
      "override sandbox",
    );
  } finally {
    fs.rmSync(tempRoot, { recursive: true, force: true });
  }
});

test("desktop proxy wrapper scopes proxy to the mux app-server child", () => {
  assert.doesNotMatch(
    desktopSharedPs1,
    /Resolve-DesktopProxySettings|Wait-ProxyReady|Apply-TemporaryProxyUserEnvironment|reg\.exe add "HKCU\\Environment"/,
  );
  assert.match(desktopSharedPs1, /\[string\]\$MuxProxyUrl/);
  assert.match(desktopSharedPs1, /\[string\]\$MuxNoProxy/);
  assert.match(desktopSharedPs1, /\[switch\]\$MuxSetAllProxy/);
  assert.match(desktopSharedPs1, /Write-MuxProxyEnvironmentFile/);
  assert.match(desktopSharedPs1, /codex-app-server-mux\.proxy-env/);
  assert.doesNotMatch(desktopSharedPs1, /GetEnvironmentVariable\(\$name\)/);
  assert.match(desktopSharedProxyPs1, /start-codex-desktop-shared\.ps1/);
  assert.match(desktopSharedProxyPs1, /\[string\]\$ProxyUrl/);
  assert.match(desktopSharedProxyPs1, /\[switch\]\$StartMobileWeb/);
  assert.match(desktopSharedProxyPs1, /Read-LocalRuntimeConfig/);
  assert.match(desktopSharedProxyPs1, /Get-ConfigValue -Config \$config -Name "proxyUrl"/);
  assert.match(desktopSharedProxyPs1, /Invoke-WebRequest -Uri \$TestUrl -Proxy \$ProxyUrl/);
  assert.match(desktopSharedProxyPs1, /Proxy is not ready/);
  assert.match(desktopSharedPs1, /"HTTP_PROXY=\$ProxyUrl"/);
  assert.match(desktopSharedPs1, /"HTTPS_PROXY=\$ProxyUrl"/);
  assert.match(desktopSharedPs1, /"ALL_PROXY=\$ProxyUrl"/);
  assert.match(desktopSharedPs1, /"NO_PROXY=\$NoProxy"/);
  assert.match(desktopSharedProxyPs1, /if \(\$proxySettings\.SetAllProxy\)/);
  assert.match(desktopSharedProxyPs1, /\$sharedArgs\.MuxProxyUrl = \$proxySettings\.Url/);
  assert.match(desktopSharedProxyPs1, /\$sharedArgs\.MuxNoProxy = \$proxySettings\.NoProxy/);
  assert.match(desktopSharedProxyPs1, /\$sharedArgs\.MuxSetAllProxy = \$true/);
  assert.match(desktopSharedProxyPs1, /Passing proxy only to the shared mux app-server child/);
  assert.doesNotMatch(desktopSharedProxyPs1, /reg\.exe add "HKCU\\Environment"/);
  assert.doesNotMatch(desktopSharedProxyPs1, /reg\.exe delete "HKCU\\Environment"/);
  assert.doesNotMatch(desktopSharedProxyPs1, /Set-Item -Path "Env:\\/);
  assert.doesNotMatch(desktopSharedProxyPs1, /Restore-TemporaryProxyUserEnvironment/);
  assert.match(desktopSharedProxyPs1, /\[string\]\$WorkerStateFile/);
  assert.match(desktopSharedProxyPs1, /Invoke-SharedProxyWorker -StateFile \$WorkerStateFile/);
  assert.match(desktopSharedProxyPs1, /Start-Process/);
  assert.match(desktopSharedProxyPs1, /-FilePath "powershell\.exe"/);
  assert.match(desktopSharedProxyPs1, /"-WorkerStateFile", \$stateFile/);
  assert.match(desktopSharedProxyPs1, /-WindowStyle Hidden/);
  assert.match(desktopSharedProxyPs1, /Codex Desktop shared launcher is running in a hidden worker/);
  assert.match(desktopSharedProxyPs1, /Proxy environment is scoped to the mux app-server child/);
  assert.match(desktopSharedProxyPs1, /start-codex-mobile-web\.ps1/);
  assert.match(desktopSharedProxyPs1, /& \$sharedLauncher @sharedArgs/);
  assert.match(desktopSharedProxyPs1, /function Test-MuxEndpointReady/);
  assert.match(desktopSharedProxyPs1, /Get-Content -LiteralPath \$EndpointFile -Raw \| ConvertFrom-Json/);
  assert.match(desktopSharedProxyPs1, /Get-Process -Id \$pidValue -ErrorAction SilentlyContinue/);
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
