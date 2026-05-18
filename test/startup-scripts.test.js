"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { test } = require("node:test");

const root = path.resolve(__dirname, "..");
const desktopSharedPs1 = fs.readFileSync(path.join(root, "start-codex-desktop-shared.ps1"), "utf8");
const restartPs1 = fs.readFileSync(path.join(root, "restart-codex-mobile-shared-chain.ps1"), "utf8");

test("desktop shared launcher keeps mux artifacts under runtime and can start local ntfy", () => {
  assert.match(desktopSharedPs1, /\[switch\]\$SkipNtfy/);
  assert.match(desktopSharedPs1, /Join-Path \$runtimeRoot "codex-app-server-mux\.exe"/);
  assert.match(desktopSharedPs1, /function Test-LocalNtfyNotificationConfig/);
  assert.match(desktopSharedPs1, /CODEX_MOBILE_NOTIFY_CONFIG_FILE/);
  assert.match(desktopSharedPs1, /CODEX_MOBILE_NTFY_URL/);
  assert.match(desktopSharedPs1, /Join-Path \$RuntimeRoot "ntfy\\start-ntfy-server\.ps1"/);
  assert.match(desktopSharedPs1, /Start-LocalNtfyIfConfigured -RuntimeRoot \$runtimeRoot/);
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
