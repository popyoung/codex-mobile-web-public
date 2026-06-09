"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { test } = require("node:test");

for (const name of [
  "CODEX_MOBILE_DISABLE_AUTH",
  "CODEX_MOBILE_KEY_FILE",
  "CODEX_MOBILE_MUX_ENDPOINT_FILE",
  "CODEX_MOBILE_NOTIFY_CONFIG_FILE",
  "CODEX_MOBILE_PUBLIC_BASE_URL",
  "CODEX_MOBILE_PUSH_SUBSCRIPTIONS_FILE",
  "CODEX_MOBILE_PUSH_VAPID_FILE",
  "CODEX_MOBILE_RUNTIME_DIR",
  "CODEX_MOBILE_UPLOAD_DIR",
  "CODEX_MOBILE_WEB_LOG_FILE",
]) {
  delete process.env[name];
}
process.env.CODEX_MOBILE_KEY = "unit-test-key";

const {
  isGenericNtfyTurnCompletedMessage,
  mobileConnectLoginUrl,
  notificationOpenPathForThread,
  notificationSpecificConversationTitle,
  ntfyHeaders,
  ntfyCompletionMetaFromObservedTurn,
  ntfyPublishUrl,
  ntfyTurnCompletedMessage,
  runtimePaths,
  serveOpenPage,
  serverRequestNotificationBody,
  serverRequestNotificationOpenLine,
  serverRequestNotificationOpenUrl,
  serverRequestNotificationTitle,
  serverRequestThreadId,
  shouldSendNtfyTurnCompleted,
} = require("../server");

function responseCapture() {
  return {
    statusCode: 0,
    headers: {},
    body: "",
    writeHead(statusCode, headers) {
      this.statusCode = statusCode;
      this.headers = headers || {};
    },
    end(body) {
      this.body = String(body || "");
    },
  };
}

function isInside(parent, child) {
  const relative = path.relative(path.resolve(parent), path.resolve(child));
  return relative === "" || (!relative.startsWith("..") && !path.isAbsolute(relative));
}

test("runtime paths keep mobile state in .runtime and mux endpoint in Codex home", () => {
  const expectedRoot = path.resolve(__dirname, "..", ".runtime");

  assert.equal(path.resolve(runtimePaths.runtimeRoot), expectedRoot);
  assert.equal(isInside(expectedRoot, runtimePaths.authKeyFile), true);
  assert.equal(isInside(expectedRoot, runtimePaths.uploadRoot), true);
  assert.equal(isInside(expectedRoot, runtimePaths.logFile), true);
  assert.equal(isInside(expectedRoot, runtimePaths.muxEndpointFile), false);
  assert.match(runtimePaths.muxEndpointFile, /[\\\/]\.codex[\\\/]app-server-mux[\\\/]endpoint\.json$/);
  assert.equal(isInside(expectedRoot, runtimePaths.notifyConfigFile), true);
  assert.equal(isInside(expectedRoot, runtimePaths.pushSubscriptionsFile), true);
  assert.equal(isInside(expectedRoot, runtimePaths.pushVapidFile), true);
});

test("connect login URL puts the access key in the fragment", () => {
  assert.equal(
    mobileConnectLoginUrl({ headers: { host: "127.0.0.1:8787" } }),
    "http://127.0.0.1:8787/#key=unit-test-key",
  );
});

test("ntfy title is encoded in the publish URL without a click action", () => {
  const title = "整理codex分支和main分支的区别";
  const publishUrl = ntfyPublishUrl({
    url: "http://127.0.0.1:2586/codex-topic?existing=1",
  }, {
    title,
  });

  const url = new URL(publishUrl);
  assert.equal(url.origin + url.pathname, "http://127.0.0.1:2586/codex-topic");
  assert.equal(url.searchParams.get("existing"), "1");
  assert.equal(url.searchParams.get("title"), title);

  const headers = ntfyHeaders({
    priority: "default",
    tags: "codex",
    token: "secret",
  }, {
    title,
    priority: "high",
    tags: "warning",
    click: "http://192.168.1.100:8787/open?thread=thread-main",
  });

  assert.equal(headers.Title, undefined);
  assert.equal(headers.Priority, "high");
  assert.equal(headers.Tags, "warning");
  assert.equal(headers.Click, undefined);
  assert.equal(headers.Authorization, "Bearer secret");
});

test("approval notifications show only reason and an open link", () => {
  const request = {
    method: "item/commandExecution/requestApproval",
    params: {
      threadId: "thread-main",
      reason: "需要查看当前时间",
      command: "Get-Date -Format o",
      cwd: "D:\\Git\\codex-mobile-web-public",
    },
  };

  const body = serverRequestNotificationBody(request);
  const openUrl = serverRequestNotificationOpenUrl(request);

  assert.equal(serverRequestThreadId(request), "thread-main");
  assert.equal(notificationOpenPathForThread("thread-main"), "/open?thread=thread-main");
  assert.equal(new URL(openUrl).pathname, "/open");
  assert.equal(new URL(openUrl).searchParams.get("thread"), "thread-main");
  assert.equal(serverRequestNotificationOpenLine(request), `Open Mobile Web: ${openUrl}`);
  assert.equal(body, `Reason: 需要查看当前时间\nOpen Mobile Web: ${openUrl}`);
  assert.doesNotMatch(body, /Command|CWD|Files|Permissions/);
  assert.doesNotMatch(body, /Get-Date|codex-mobile-web-public/);
});

test("approval notification title uses the conversation title when available", async () => {
  const title = await serverRequestNotificationTitle({
    method: "item/permissions/requestApproval",
    params: {
      threadId: "thread-main",
      threadTitle: "整理codex分支和main分支的区别，看看多了什么功能",
      reason: "需要网络权限",
      permissions: { network: "allow" },
    },
  });

  assert.equal(title, "整理codex分支和main分支的区别，看看多了什么功能");
});

test("turn completion ntfy message uses conversation title, reply preview, and open link", async () => {
  const message = await ntfyTurnCompletedMessage({
    threadId: "thread-main",
    turnId: "turn-main",
  }, {
    threadTitle: "真实会话标题",
    replyPreview: "处理完成，可以查看结果。",
    completedAt: Date.UTC(2026, 4, 19, 0, 0, 0),
  });

  assert.equal(message.title, "真实会话标题");
  assert.match(message.body, /^处理完成，可以查看结果。\nOpen Mobile Web: http:\/\//);
  const openUrl = message.body.split("Open Mobile Web: ")[1];
  assert.equal(new URL(openUrl).pathname, "/open");
  assert.equal(new URL(openUrl).searchParams.get("thread"), "thread-main");
  assert.equal(message.click, undefined);
  assert.doesNotMatch(message.body, /turn-main|Codex Mobile Web/);
});

test("notification conversation titles reject identifiers and placeholders", () => {
  assert.equal(notificationSpecificConversationTitle("019e353d-6bb3-79b3-9112-7c9e27b19578"), "");
  assert.equal(notificationSpecificConversationTitle("019e353d...9578"), "");
  assert.equal(notificationSpecificConversationTitle("Codex Mobile Web"), "");
  assert.equal(notificationSpecificConversationTitle("# \u538b\u7f29\u7eed\u63a5\u542f\u52a8\u4e0a\u4e0b\u6587"), "");
  assert.equal(notificationSpecificConversationTitle("\u538b\u7f29\u7eed\u63a5\u542f\u52a8\u4e0a\u4e0b\u6587: thread-main"), "");
  assert.equal(notificationSpecificConversationTitle("\u8c03\u8bd5QMT\u7b56\u7565"), "\u8c03\u8bd5QMT\u7b56\u7565");
  assert.equal(notificationSpecificConversationTitle("真实会话标题"), "真实会话标题");
});

test("turn completion title skips continuation bootstrap context titles", async () => {
  const message = await ntfyTurnCompletedMessage({
    threadId: "thread-main",
    turnId: "turn-main",
    threadTitle: "# \u538b\u7f29\u7eed\u63a5\u542f\u52a8\u4e0a\u4e0b\u6587",
  }, {
    params: {
      thread: {
        id: "thread-main",
        name: "\u8c03\u8bd5QMT\u7b56\u7565",
      },
    },
    replyPreview: "\u5df2\u5b8c\u6210\u3002",
    completedAt: Date.UTC(2026, 5, 1, 0, 0, 0),
  });

  assert.equal(message.title, "\u8c03\u8bd5QMT\u7b56\u7565");
  assert.doesNotMatch(message.title, /\u538b\u7f29\u7eed\u63a5\u542f\u52a8\u4e0a\u4e0b\u6587/);
});

test("ntfy turn completion uses main-thread filtering", () => {
  const options = (classification) => ({
    classifyThread: () => classification,
    forget: false,
    log: false,
  });

  assert.equal(shouldSendNtfyTurnCompleted({
    turnId: "turn-main",
    threadId: "thread-main",
  }, options("main")), true);

  assert.equal(shouldSendNtfyTurnCompleted({
    turnId: "turn-unknown",
    threadId: "019e4079-2826-72d3-94f6-12464d515134",
  }, options("unknown")), false);

  assert.equal(shouldSendNtfyTurnCompleted({
    turnId: "turn-child",
    threadId: "thread-child",
  }, options("subagent")), false);

  assert.equal(shouldSendNtfyTurnCompleted({
    turnId: "turn-agent",
    threadId: "thread-main",
    agentRole: "explorer",
  }, options("main")), false);
});

test("ntfy completion requires a previously observed turn start", () => {
  const completionParams = {
    threadId: "thread-main",
    turn: {
      id: "turn-main",
      completedAt: Date.UTC(2026, 4, 22, 10, 0, 0),
    },
  };

  assert.equal(ntfyCompletionMetaFromObservedTurn(completionParams, new Map()), null);

  const observed = new Map([[
    "turn-main",
    {
      turnId: "turn-main",
      threadId: "thread-main",
      threadTitle: "真实会话标题",
      observedAt: Date.UTC(2026, 4, 22, 9, 59, 0),
      startedAt: Date.UTC(2026, 4, 22, 9, 59, 0),
    },
  ]]);
  const meta = ntfyCompletionMetaFromObservedTurn(completionParams, observed);

  assert.equal(meta.turnId, "turn-main");
  assert.equal(meta.threadId, "thread-main");
  assert.equal(meta.threadTitle, "真实会话标题");
  assert.equal(meta.completedAt, Date.UTC(2026, 4, 22, 10, 0, 0));
});

test("generic ntfy turn completion fallback is detected as non-actionable", () => {
  assert.equal(isGenericNtfyTurnCompletedMessage({
    title: "Codex Mobile Web",
    body: "Turn completed - 2026-05-19 21:47:09\nOpen Mobile Web: http://192.168.1.100:8787/open?thread=019e4079-2826-72d3-94f6-12464d515134",
  }), true);

  assert.equal(isGenericNtfyTurnCompletedMessage({
    title: "真实会话标题",
    body: "Turn completed - 2026-05-19 21:47:09\nOpen Mobile Web: http://192.168.1.100:8787/open?thread=thread-main",
  }), false);

  assert.equal(isGenericNtfyTurnCompletedMessage({
    title: "Codex Mobile Web",
    body: "已经处理完成。\nOpen Mobile Web: http://192.168.1.100:8787/open?thread=thread-main",
  }), false);
});

test("turn completion title avoids rollout guesses while body can use rollout reply preview", async (t) => {
  const rolloutPath = path.join(os.tmpdir(), `codex-mobile-web-rollout-title-${process.pid}-${Date.now()}.jsonl`);
  const agentsInstructions = {
    type: "response_item",
    payload: {
      type: "message",
      role: "user",
      content: [{
        type: "input_text",
        text: "# AGENTS.md instructions for D:\\Git\\QMT\n\n<INSTRUCTIONS>\n# AI 贡献要求\n...</INSTRUCTIONS>",
      }],
    },
  };
  const assistantReply = {
    type: "response_item",
    payload: {
      type: "message",
      role: "assistant",
      content: [{ type: "output_text", text: "已完成检查，发现两个可疑点。" }],
    },
  };

  fs.writeFileSync(rolloutPath, `${JSON.stringify(agentsInstructions)}\n${JSON.stringify(assistantReply)}\n`, "utf8");
  t.after(() => fs.rmSync(rolloutPath, { force: true }));

  const message = await ntfyTurnCompletedMessage({
    turnId: "turn-main",
  }, {
    params: {
      thread: {
        rolloutPath,
      },
    },
  });

  assert.equal(message.title, "Codex Mobile Web");
  assert.match(message.body, /^已完成检查，发现两个可疑点。\nOpen Mobile Web:/);
  assert.doesNotMatch(message.title, /AGENTS\.md/);
});

test("/open serves a bridge page instead of redirecting", () => {
  const res = responseCapture();
  serveOpenPage({
    url: "/open?thread=thread-main",
    headers: { host: "127.0.0.1:8787" },
  }, res);

  assert.equal(res.statusCode, 200);
  assert.match(res.headers["Content-Type"], /text\/html/);
  assert.equal(res.headers.Location, undefined);
  assert.match(res.body, /new BroadcastChannel\("codex-mobile-web-open"\)/);
  assert.match(res.body, /localStorage\.setItem\("codexMobileOpenTarget"/);
  assert.match(res.body, /window\.location\.replace\(targetUrl\)/);
  assert.match(res.body, /const targetPath = "\/\?thread=thread-main"/);
});
