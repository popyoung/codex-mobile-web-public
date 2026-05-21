"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const http = require("node:http");
const os = require("node:os");
const path = require("node:path");
const { test } = require("node:test");

function listen(server) {
  return new Promise((resolve, reject) => {
    server.once("error", reject);
    server.listen(0, "127.0.0.1", () => {
      server.off("error", reject);
      resolve();
    });
  });
}

function close(server) {
  return new Promise((resolve) => server.close(resolve));
}

function withEnvironment(values, fn) {
  const saved = {};
  for (const key of Object.keys(values)) {
    saved[key] = Object.prototype.hasOwnProperty.call(process.env, key) ? process.env[key] : undefined;
    if (values[key] === undefined) delete process.env[key];
    else process.env[key] = values[key];
  }
  return Promise.resolve()
    .then(fn)
    .finally(() => {
      for (const [key, value] of Object.entries(saved)) {
        if (value === undefined) delete process.env[key];
        else process.env[key] = value;
      }
    });
}

test("ntfy delivery ignores proxy environment variables", async (t) => {
  const runtimeRoot = fs.mkdtempSync(path.join(os.tmpdir(), "codex-mobile-ntfy-direct-"));
  t.after(() => fs.rmSync(runtimeRoot, { recursive: true, force: true }));

  let received = null;
  const ntfyServer = http.createServer((req, res) => {
    const chunks = [];
    req.on("data", (chunk) => chunks.push(chunk));
    req.on("end", () => {
      received = {
        method: req.method,
        url: req.url,
        headers: req.headers,
        body: Buffer.concat(chunks).toString("utf8"),
      };
      res.writeHead(200, { "Content-Type": "text/plain" });
      res.end("ok");
    });
  });
  await listen(ntfyServer);
  t.after(() => close(ntfyServer));

  const notifyConfigFile = path.join(runtimeRoot, "notify.json");
  const ntfyUrl = `http://127.0.0.1:${ntfyServer.address().port}/codex-topic`;
  fs.writeFileSync(notifyConfigFile, JSON.stringify({
    type: "ntfy",
    ntfyUrl,
  }), "utf8");

  await withEnvironment({
    CODEX_MOBILE_KEY: "unit-test-key",
    CODEX_MOBILE_NOTIFY_CONFIG_FILE: notifyConfigFile,
    CODEX_MOBILE_NOTIFY_DISABLED: "",
    CODEX_MOBILE_RUNTIME_DIR: runtimeRoot,
    HTTP_PROXY: "http://127.0.0.1:9",
    HTTPS_PROXY: "http://127.0.0.1:9",
    ALL_PROXY: "http://127.0.0.1:9",
  }, async () => {
    delete require.cache[require.resolve("../server")];
    const { sendNtfyNotification } = require("../server");

    const result = await sendNtfyNotification({
      title: "proxy isolation test",
      body: "ntfy should use the local direct server",
      priority: "high",
      tags: "test",
    });

    assert.deepEqual(result, { sent: 1, skipped: false });
    assert.equal(received.method, "POST");
    assert.equal(received.body, "ntfy should use the local direct server");
    assert.equal(received.headers.priority, "high");
    assert.equal(received.headers.tags, "test");
    assert.equal(new URL(`http://127.0.0.1${received.url}`).searchParams.get("title"), "proxy isolation test");
  });
});
