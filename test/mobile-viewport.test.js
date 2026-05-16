"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { test } = require("node:test");

const indexHtml = fs.readFileSync(path.resolve(__dirname, "..", "public", "index.html"), "utf8");
const appJs = fs.readFileSync(path.resolve(__dirname, "..", "public", "app.js"), "utf8");
const stylesCss = fs.readFileSync(path.resolve(__dirname, "..", "public", "styles.css"), "utf8");
const swJs = fs.readFileSync(path.resolve(__dirname, "..", "public", "sw.js"), "utf8");
const serverJs = fs.readFileSync(path.resolve(__dirname, "..", "server.js"), "utf8");

test("mobile viewport and early guards disable page zoom", () => {
  assert.match(indexHtml, /name="viewport" content="[^"]*maximum-scale=1/);
  assert.match(indexHtml, /name="viewport" content="[^"]*minimum-scale=1/);
  assert.match(indexHtml, /name="viewport" content="[^"]*user-scalable=no/);
  assert.match(indexHtml, /addEventListener\("gesturestart", preventZoom, \{ passive: false \}\)/);
  assert.match(indexHtml, /addEventListener\("gesturechange", preventZoom, \{ passive: false \}\)/);
  assert.match(indexHtml, /addEventListener\("dblclick", preventZoom, \{ passive: false \}\)/);
  assert.match(indexHtml, /lastTouchEndAt < 320/);
  assert.match(stylesCss, /html,\s*\nbody\s*{[\s\S]*touch-action:\s*pan-x pan-y;/);
});

test("public app shell cache advances after frontend visibility changes", () => {
  assert.match(swJs, /codex-mobile-shell-v54/);
  assert.match(swJs, /"\/api-client\.js"/);
  assert.match(swJs, /"\/runtime-settings\.js"/);
  assert.match(swJs, /"\/draft-store\.js"/);
  assert.match(swJs, /"\/markdown-renderer\.js"/);
  assert.match(appJs, /navigator\.serviceWorker\.register\("\/sw\.js"\)/);
  assert.match(appJs, /registration\.update\(\)\.catch/);
});

test("browser web push controls and handlers are removed", () => {
  assert.doesNotMatch(indexHtml, /pushNotifications/);
  assert.doesNotMatch(appJs, /PushManager/);
  assert.doesNotMatch(appJs, /Notification\.requestPermission/);
  assert.doesNotMatch(appJs, /\/api\/push\//);
  assert.doesNotMatch(swJs, /addEventListener\("push"/);
  assert.doesNotMatch(swJs, /addEventListener\("notificationclick"/);
});

test("turn completion can surface an in-page toast without browser push support", () => {
  assert.match(indexHtml, /id="completionToast"/);
  assert.match(stylesCss, /\.completion-toast\.visible/);
  assert.match(appJs, /function showCompletionToast\(threadId, threadName\)/);
  assert.match(appJs, /method === "turn\/completed"[\s\S]*showCompletionAlert/);
});

test("composer includes a Git branch control between permission and quota", () => {
  assert.match(indexHtml, /id="composerPermissionControl"[\s\S]*id="gitBranchControl"[\s\S]*id="quotaUsage"/);
  assert.match(indexHtml, /id="gitBranchPanel"/);
  assert.match(appJs, /\/api\/git\/branches/);
  assert.match(appJs, /\/api\/git\/checkout/);
});

test("ntfy notification links use the lightweight open bridge", () => {
  assert.match(serverJs, /function notificationOpenUrlForThread\(threadId\)/);
  assert.match(serverJs, /new URL\(notificationOpenUrlForThread\(threadId\),/);
  assert.match(swJs, /url\.pathname === "\/open"/);
  assert.match(appJs, /codex-mobile-web-open/);
  assert.match(appJs, /codex-mobile-open-ack/);
  assert.match(serverJs, /window\.location\.replace\(targetUrl\)/);
  assert.match(appJs, /codexMobileOpenTarget/);
});

test("notification recovery scans recent completed turns", () => {
  assert.match(serverJs, /CODEX_MOBILE_NOTIFY_RECOVERY_WINDOW_MS/);
  assert.match(serverJs, /function hydrateNotifySentTurnsFromAudit\(limit = 500\)/);
  assert.match(serverJs, /hasNotifySentTurn\(threadId, turnId\)/);
  assert.match(serverJs, /function maybeSendRecentUnobservedSnapshotCompletion\(thread, source = "snapshot"\)/);
  assert.match(serverJs, /thread\.turns\) \? thread\.turns\.slice\(-12\)\.reverse\(\) : \[\]/);
  assert.match(serverJs, /snapshotTurnCompletedAt\(turn, null\)/);
  assert.match(serverJs, /sendTurnCompletedNotifications\(meta, params\)/);
});
