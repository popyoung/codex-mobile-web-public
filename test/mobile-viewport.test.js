"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { test } = require("node:test");

const indexHtml = fs.readFileSync(path.resolve(__dirname, "..", "public", "index.html"), "utf8");
const appJs = fs.readFileSync(path.resolve(__dirname, "..", "public", "app.js"), "utf8");
const stylesCss = fs.readFileSync(path.resolve(__dirname, "..", "public", "styles.css"), "utf8");
const swJs = fs.readFileSync(path.resolve(__dirname, "..", "public", "sw.js"), "utf8");
const viewportMetricsJs = fs.readFileSync(path.resolve(__dirname, "..", "public", "viewport-metrics.js"), "utf8");
const serverJs = fs.readFileSync(path.resolve(__dirname, "..", "server.js"), "utf8");

test("mobile viewport and early guards disable page zoom", () => {
  assert.match(indexHtml, /name="viewport" content="[^"]*maximum-scale=1/);
  assert.match(indexHtml, /name="viewport" content="[^"]*minimum-scale=1/);
  assert.match(indexHtml, /name="viewport" content="[^"]*user-scalable=no/);
  assert.match(indexHtml, /addEventListener\("gesturestart", preventZoom, \{ passive: false \}\)/);
  assert.match(indexHtml, /addEventListener\("gesturechange", preventZoom, \{ passive: false \}\)/);
  assert.match(indexHtml, /addEventListener\("dblclick", preventZoom, \{ passive: false \}\)/);
  assert.match(indexHtml, /lastTouchEndAt < 320/);
  assert.match(indexHtml, /<script src="\/viewport-metrics\.js"><\/script>/);
  assert.match(indexHtml, /<script src="\/conversation-scroll\.js"><\/script>/);
  assert.match(appJs, /const viewportMetrics = window\.CodexViewportMetrics/);
  assert.match(appJs, /viewportMetrics\.measureViewport\(\{/);
  assert.match(viewportMetricsJs, /const keyboardShrunk = keyboardCandidate && keyboardInputActive/);
  assert.match(viewportMetricsJs, /const height = keyboardShrunk \? visualBottom : Math\.max\(visualBottom \|\| 0, layout \|\| 0\)/);
  assert.match(appJs, /if \(viewport\.keyboardShrunk\) \{[\s\S]*--app-height/);
  assert.match(appJs, /document\.documentElement\.style\.removeProperty\("--app-height"\)/);
  assert.match(appJs, /document\.documentElement\.classList\.toggle\("keyboard-open", viewport\.keyboardShrunk\)/);
  assert.match(stylesCss, /html,\s*\nbody\s*{[\s\S]*touch-action:\s*pan-x pan-y;/);
  assert.match(stylesCss, /html\s*{[\s\S]*height:\s*-webkit-fill-available;/);
  assert.match(stylesCss, /body\s*{[\s\S]*min-height:\s*-webkit-fill-available;/);
  assert.match(stylesCss, /html\.keyboard-open \.composer\s*{[\s\S]*padding-bottom:\s*12px;/);
  assert.match(stylesCss, /@media \(max-width: 760px\)[\s\S]*html\.keyboard-open \.composer\s*{[\s\S]*padding-bottom:\s*7px;/);
});

test("public app shell cache advances after frontend visibility changes", () => {
  assert.match(swJs, /codex-mobile-shell-v64/);
  assert.match(appJs, /CLIENT_BUILD_ID = "0\.1\.9\|codex-mobile-shell-v64"/);
  assert.match(swJs, /"\/api-client\.js"/);
  assert.match(swJs, /"\/runtime-settings\.js"/);
  assert.match(swJs, /"\/draft-store\.js"/);
  assert.match(swJs, /"\/markdown-renderer\.js"/);
  assert.match(swJs, /"\/viewport-metrics\.js"/);
  assert.match(swJs, /"\/conversation-scroll\.js"/);
  assert.match(appJs, /"\/viewport-metrics\.js"/);
  assert.match(appJs, /"\/conversation-scroll\.js"/);
  assert.match(appJs, /navigator\.serviceWorker\.register\("\/sw\.js"\)/);
  assert.match(appJs, /state\.serviceWorkerRegistration\.update\(\)\.catch/);
});

test("message composer is kept visible during mobile keyboard and IME changes", () => {
  assert.match(viewportMetricsJs, /function scrollDeltaToRevealRect\(input = \{\}\)/);
  assert.match(appJs, /function ensureFocusedComposerVisible\(\)/);
  assert.match(appJs, /viewportMetrics\.scrollDeltaToRevealRect\(\{/);
  assert.match(appJs, /"messageInput"\)\.addEventListener\("focus", \(\) => scheduleFocusedComposerVisible\(\)\)/);
  assert.match(appJs, /"messageInput"\)\.addEventListener\("compositionupdate", \(\) => scheduleFocusedComposerVisible/);
  assert.match(appJs, /window\.visualViewport\.addEventListener\("resize", \(\) => \{[\s\S]*scheduleFocusedComposerVisible\(\)/);
});

test("push notification control stays hidden when the browser cannot enable it", () => {
  assert.doesNotMatch(appJs, /HTTPS required/);
  assert.doesNotMatch(appJs, /Notifications unavailable/);
  assert.doesNotMatch(appJs, /Notifications unsupported/);
  assert.match(appJs, /const hideButton = \(\) => \{/);
  assert.match(appJs, /if \(!window\.isSecureContext\) \{[\s\S]*hideButton\(\);[\s\S]*return;[\s\S]*\}/);
});

test("connect page uses QR login with a URL fragment key", () => {
  assert.match(serverJs, /CODEX_MOBILE_PUBLIC_BASE_URL/);
  assert.match(serverJs, /QRCode\.toDataURL\(loginUrl/);
  assert.match(serverJs, /target\.hash = `key=\$\{encodeURIComponent\(AUTH_KEY\)\}`/);
  assert.match(serverJs, /url\.pathname === "\/connect"/);
  assert.match(appJs, /function consumeConnectionKeyFromUrl\(\)/);
  assert.match(appJs, /hashParams\.get\("key"\)/);
  assert.match(appJs, /window\.history\.replaceState/);
});

test("ntfy notifications are additive to web push and include approvals", () => {
  assert.match(serverJs, /CODEX_MOBILE_NTFY_URL/);
  assert.match(serverJs, /function notifyConfig\(\)/);
  assert.match(serverJs, /replace\(\s*\/\^\\uFEFF\/,\s*""\)/);
  assert.match(serverJs, /notify:\s*notifyPublicStatus\(\)/);
  assert.match(serverJs, /url\.pathname === "\/api\/notify\/test"/);
  assert.match(serverJs, /sendWebPushToAll\(payload\)/);
  assert.match(serverJs, /sendNtfyTurnCompleted\(meta/);
  assert.match(serverJs, /function notificationPreviewText\(value, maxChars = 260\)/);
  assert.match(serverJs, /function ntfyPublishUrl\(config, message = \{\}\)/);
  assert.match(serverJs, /url\.searchParams\.set\("title", title\)/);
  assert.doesNotMatch(serverJs, /headers\.Title = title/);
  assert.doesNotMatch(serverJs, /headers\.Click = click/);
  assert.doesNotMatch(serverJs, /click: openUrl/);
  assert.match(serverJs, /Open Mobile Web: \$\{openUrl\}/);
  assert.match(serverJs, /title: threadTitle/);
  assert.match(serverJs, /url\.pathname === "\/open"/);
  assert.match(serverJs, /function serveOpenPage\(req, res\)/);
  assert.match(serverJs, /new BroadcastChannel\("codex-mobile-web-open"\)/);
  assert.match(appJs, /function installOpenBridgeHandler\(\)/);
  assert.match(appJs, /codexMobileOpenTarget/);
  assert.match(serverJs, /function notificationConversationTitle\(value\)/);
  assert.match(serverJs, /readThreadSummaryFromAppServer\(codex, threadId\)/);
  assert.match(serverJs, /function lanAddressForPhone\(\)/);
  assert.match(serverJs, /configuredPublicBaseUrl\(\) \|\| `http:\/\/\$\{lanAddressForPhone\(\)\}:\$\{PORT\}`/);
  assert.match(serverJs, /maybeSendServerRequestNotification\(request\)/);
  assert.match(serverJs, /ACTIONABLE_APPROVAL_METHODS\.has\(request\.method\)/);
  assert.match(serverJs, /async function serverRequestNotificationTitle\(request\)/);
  assert.match(serverJs, /resolveNtfyThreadTitle\(\{ threadId \}, \{ params:/);
  assert.match(serverJs, /serverRequestNotificationOpenUrl\(request\)/);
  assert.match(serverJs, /Reason: \$\{compact\.reason \|\| "Approval required"\}/);
  assert.match(serverJs, /Open Mobile Web: \$\{openUrl\}/);
  assert.doesNotMatch(serverJs, /return "Codex approval needed"/);
  assert.doesNotMatch(serverJs, /Command: \$\{compact\.command\}/);
  assert.doesNotMatch(serverJs, /CWD: \$\{compact\.cwd\}/);
  assert.doesNotMatch(serverJs, /Files: \$\{compact\.fileNames/);
  assert.doesNotMatch(serverJs, /Permissions: \$\{compactOneLine/);
});
