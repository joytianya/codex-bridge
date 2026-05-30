import test from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { tmpdir } from "node:os";
import { patchExtractedCodexApp, MARKERS } from "../scripts/patch-codex-desktop.mjs";

function fixtureRoot() {
  const root = mkdtempSync(join(tmpdir(), "codex-bridge-test-"));
  const assets = join(root, "webview", "assets");
  const build = join(root, ".vite", "build");
  mkdirSync(assets, { recursive: true });
  mkdirSync(build, { recursive: true });

  writeFileSync(
    join(assets, "plugin-auth-abc.js"),
    "function a(b){return b!==`chatgpt`}export{a as t};\n",
  );

  writeFileSync(
    join(assets, "app-server-manager-signals-abc.js"),
    [
      "function It(e,t){return Ft.sendRequest(e,t)}",
      "class M{constructor(e){this.hostId=e}",
      "async getAccount(){return this.sendRequest(`account/read`,{refreshToken:!1})}}",
    ].join(""),
  );

  writeFileSync(
    join(assets, "use-auth-abc.js"),
    [
      "function u(e){return {planAtLogin:e.account?.type===`chatgpt`?e.account.planType:null}}",
      "function v(y,_){return {accountId:null,userId:null,setAuthMethod:_}}",
    ].join(""),
  );

  writeFileSync(
    join(assets, "plugins-hook-abc.js"),
    "const availablePlugins=1;function h(){return `list-plugins`}let L=R&&RQ.isLoading||PQ.isLoading||A.isLoading||B.isLoading||C.isLoading,F=1;",
  );

  writeFileSync(
    join(assets, "plugins-page-abc.js"),
    "function p(){return `list-plugin-catalog`}let L=R&&RQ.isLoading||CQ.isLoading,Z=1;",
  );

  writeFileSync(
    join(build, "main-abc.js"),
    [
      "function OJ(){return true}function BJ(i){return i}",
      "var browser={webRequest:{onBeforeSendHeaders:{addListener(){}}}};",
      "var HJ=!1,UJ=new WeakSet;function WJ(){",
      "browser.webRequest.onBeforeSendHeaders.addListener(t=>{let i=t.requestHeaders;r({requestHeaders:OJ({frame:t.frame,requestHeaders:i,url:t.url})?BJ(i,",
      "[]);",
      "}",
    ].join(""),
  );

  return root;
}

test("patches auth gate, account fallback, auth fields, loading gates, and WHAM headers", () => {
  const root = fixtureRoot();
  const result = patchExtractedCodexApp(root);

  assert.equal(result.pluginAuth.status, "patched");
  assert.equal(result.accountFallback.status, "patched");
  assert.equal(result.authFields.status, "patched");
  assert.equal(result.pluginsHookLoading.status, "patched");
  assert.equal(result.pluginsPageLoading.status, "patched");
  assert.equal(result.whamDesktopAuth.status, "patched");

  const pluginAuth = readFileSync(join(root, "webview", "assets", "plugin-auth-abc.js"), "utf8");
  assert.match(pluginAuth, /return !1/);
  assert.match(pluginAuth, /codex-bridge:plugin-auth-open/);

  const account = readFileSync(join(root, "webview", "assets", "app-server-manager-signals-abc.js"), "utf8");
  assert.match(account, /codexBridgeReadChatGptAccount/);
  assert.match(account, /auth\.json/);
  assert.match(account, /requiresOpenaiAuth:!1/);

  const main = readFileSync(join(root, ".vite", "build", "main-abc.js"), "utf8");
  assert.match(main, /codexBridgeWhamDesktopAuthHeaders/);
  assert.match(main, /Authorization/);
  assert.match(main, /ChatGPT-Account-Id/);
});

test("patching is idempotent", () => {
  const root = fixtureRoot();
  patchExtractedCodexApp(root);
  const second = patchExtractedCodexApp(root);

  assert.equal(second.pluginAuth.status, "already-patched");
  assert.equal(second.accountFallback.status, "already-patched");
  assert.equal(second.whamDesktopAuth.status, "already-patched");

  const account = readFileSync(join(root, "webview", "assets", "app-server-manager-signals-abc.js"), "utf8");
  assert.equal(account.split(MARKERS.pluginAccountFallback).length - 1, 1);

  const main = readFileSync(join(root, ".vite", "build", "main-abc.js"), "utf8");
  assert.equal(main.split(MARKERS.whamDesktopAuth).length - 1, 1);
});
