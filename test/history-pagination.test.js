"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { test } = require("node:test");

const root = path.resolve(__dirname, "..");
const appJs = fs.readFileSync(path.join(root, "public", "app.js"), "utf8");
const serverJs = fs.readFileSync(path.join(root, "server.js"), "utf8");

test("thread detail keeps app-server turns-list pagination cursor", () => {
  assert.match(serverJs, /thread\.mobileOlderTurnsCursor = String\(turnsResult\.nextCursor\)/);
  assert.match(serverJs, /thread\.mobileHasOlderTurns = true/);
});

test("mobile thread view can load older turns by cursor", () => {
  assert.match(appJs, /data-load-older-turns/);
  assert.match(appJs, /function loadOlderThreadTurns\(options = \{\}\)/);
  assert.match(appJs, /const preserveScroll = Boolean\(options\.preserveScroll\)/);
  assert.match(appJs, /cursor: threadTurnsCursorParam\(cursor\)/);
  assert.match(appJs, /\/api\/threads\/\$\{encodeURIComponent\(threadId\)\}\/turns\?\$\{params\.toString\(\)\}/);
  assert.match(appJs, /preserveConversationScrollAfterPrepend\(previousScrollTop, previousScrollHeight\)/);
  assert.match(appJs, /loadOlderThreadTurns\(\{ preserveScroll: true, source: "scroll-top" \}\)/);
  assert.match(appJs, /loadOlderThreadTurns\(\{ preserveScroll: true, source: "button" \}\)/);
});
