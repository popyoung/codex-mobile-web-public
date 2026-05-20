"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { test } = require("node:test");

const serverJs = fs.readFileSync(path.resolve(__dirname, "..", "server.js"), "utf8");
const readme = fs.readFileSync(path.resolve(__dirname, "..", "README.md"), "utf8");

test("app-server requests do not send deprecated extended-history persistence", () => {
  assert.doesNotMatch(serverJs, /persistExtendedHistory/);
});

test("README explains the limited-history replacement strategy", () => {
  assert.match(readme, /limited history persistence/);
  assert.match(readme, /Mobile Web 不再发送该废弃参数/);
  assert.match(readme, /handoff 文件、lineage 和 bootstrap 上下文/);
});
