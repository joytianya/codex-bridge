#!/usr/bin/env node

import { existsSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { join, relative } from "node:path";
import { fileURLToPath } from "node:url";

export const MARKERS = {
  pluginAuthOpen: "/*codex-bridge:plugin-auth-open*/",
  pluginAccountFallback: "/*codex-bridge:plugin-account-fallback*/",
  authAccountFields: "/*codex-bridge:auth-account-fields*/",
  pluginsHookLoading: "/*codex-bridge:plugins-loading*/",
  pluginsPageLoading: "/*codex-bridge:plugins-page-loading*/",
  whamDesktopAuth: "/*codex-bridge:wham-desktop-auth*/",
};

export function patchExtractedCodexApp(root) {
  const assetsDir = join(root, "webview", "assets");
  if (!existsSync(assetsDir)) {
    throw new Error(`Cannot find webview assets directory: ${assetsDir}`);
  }

  const pluginAuth = patchPluginAuthGate(assetsDir);
  const accountFallback = patchPluginAccountFallback(assetsDir);
  const authFields = patchUseAuthAccountFields(assetsDir);
  const pluginsHookLoading = patchPluginsHookLoadingGate(assetsDir);
  const pluginsPageLoading = patchPluginsPageLoadingGate(assetsDir);
  const whamDesktopAuth = patchWhamDesktopAuth(root);

  return {
    pluginAuth: withRelativePath(root, pluginAuth),
    accountFallback: withRelativePath(root, accountFallback),
    authFields: withRelativePath(root, authFields),
    pluginsHookLoading: withRelativePath(root, pluginsHookLoading),
    pluginsPageLoading: withRelativePath(root, pluginsPageLoading),
    whamDesktopAuth: withRelativePath(root, whamDesktopAuth),
  };
}

function withRelativePath(root, result) {
  return {
    ...result,
    path: result.path == null ? null : relative(root, result.path),
  };
}

function jsFiles(dir) {
  return readdirSync(dir)
    .filter((name) => /\.js$/.test(name))
    .map((name) => join(dir, name));
}

function patchPluginAuthGate(assetsDir) {
  const candidates = jsFiles(assetsDir).filter(
    (path) => /\/plugin-auth-[^/]+\.js$/.test(path) || /\/gradient-[^/]+\.js$/.test(path),
  );

  for (const path of candidates) {
    const data = readFileSync(path, "utf8");
    if (!isPluginAuthGateCandidate(path, data)) continue;

    if (data.includes(MARKERS.pluginAuthOpen)) {
      return { path, status: "already-patched" };
    }

    const patched = data.replace(
      /function\s+([A-Za-z_$][\w$]*)\(([^)]*)\)\{return \2!==`chatgpt`\}(export\{\1 as t\};?)?/,
      (_match, fn, arg, exportPart = "") =>
        `function ${fn}(${arg}){return !1${MARKERS.pluginAuthOpen}}${exportPart}`,
    );

    if (patched !== data) {
      writeFileSync(path, patched);
      return { path, status: "patched" };
    }
  }

  return { path: candidates[0] ?? null, status: candidates.length === 0 ? "not-found" : "pattern-not-found" };
}

function isPluginAuthGateCandidate(path, data) {
  if (/\/plugin-auth-[^/]+\.js$/.test(path)) return true;
  return (
    /\/gradient-[^/]+\.js$/.test(path) &&
    data.includes("new URL(`gradient-") &&
    /function\s+([A-Za-z_$][\w$]*)\(([^)]*)\)\{return \2!==`chatgpt`\}/.test(data)
  );
}

function patchPluginAccountFallback(assetsDir) {
  const candidates = jsFiles(assetsDir).filter((path) => /\/app-server-manager-signals-[^/]+\.js$/.test(path));

  for (const path of candidates) {
    const data = readFileSync(path, "utf8");
    if (data.includes(MARKERS.pluginAccountFallback)) {
      return { path, status: "already-patched" };
    }

    const getAccount = "async getAccount(){return this.sendRequest(`account/read`,{refreshToken:!1})}";
    if (!data.includes(getAccount)) continue;

    const requestBridge = data.match(/function\s+([A-Za-z_$][\w$]*)\(e,t\)\{return [A-Za-z_$][\w$]*\.sendRequest\(e,t\)\}/);
    if (requestBridge == null) continue;

    const [, requestBridgeFunction] = requestBridge;
    const helperInserted = data.replace(requestBridge[0], (match) => `${match}${pluginAccountFallbackHelper(requestBridgeFunction)}`);
    const patched = helperInserted.replaceAll(
      getAccount,
      "async getAccount(){return codexBridgeAccountForPlugins(this.hostId,()=>this.sendRequest(`account/read`,{refreshToken:!1}))}",
    );

    if (patched !== data) {
      writeFileSync(path, patched);
      return { path, status: "patched" };
    }
  }

  return { path: candidates[0] ?? null, status: candidates.length === 0 ? "not-found" : "pattern-not-found" };
}

function pluginAccountFallbackHelper(requestBridgeFunction) {
  return [
    "async function codexBridgeDecodeJwtPayload(e){try{let t=String(e??``).split(`.`)[1];if(t==null)return null;t=t.replaceAll(`-`,`+`).replaceAll(`_`,`/`);let n=(4-t.length%4)%4;return JSON.parse(globalThis.atob(`${t}${`=`.repeat(n)}`))}catch{return null}}",
    `async function codexBridgeReadChatGptAccount(e){try{let t=await ${requestBridgeFunction}(\`codex-home\`,{hostId:e}),n=t?.codexHome;if(typeof n!==\`string\`||n.length===0)return null;let r=await ${requestBridgeFunction}(\`read-file\`,{hostId:e,path:\`\${n.replace(/[/]+$/,\`\`)}/auth.json\`}),i=JSON.parse(r?.contents??\`\`);if(i?.auth_mode!==\`chatgpt\`)return null;let a=i.tokens??{},o=codexBridgeDecodeJwtPayload(a.id_token??a.access_token),s=o?.[\`https://api.openai.com/auth\`]??{},c=o?.[\`https://api.openai.com/profile\`]??{},l=typeof c.email===\`string\`?c.email:typeof o?.email===\`string\`?o.email:\`\`,u=typeof s.chatgpt_account_id===\`string\`?s.chatgpt_account_id:typeof a.account_id===\`string\`?a.account_id:null,d=typeof s.chatgpt_user_id===\`string\`?s.chatgpt_user_id:null,f=typeof s.chatgpt_plan_type===\`string\`?s.chatgpt_plan_type:\`unknown\`;return l.length===0&&u==null&&d==null?null:{account:{type:\`chatgpt\`,email:l,planType:f,accountId:u,userId:d},requiresOpenaiAuth:!1}}catch{return null}}`,
    "async function codexBridgeAccountForPlugins(e,t){let n=await t();if(n?.account!=null||n?.requiresOpenaiAuth!==!1)return n;return(await codexBridgeReadChatGptAccount(e))??n}",
    MARKERS.pluginAccountFallback,
  ].join("");
}

function patchUseAuthAccountFields(assetsDir) {
  const candidates = jsFiles(assetsDir).filter((path) => /\/use-auth-[^/]+\.js$/.test(path));

  for (const path of candidates) {
    const data = readFileSync(path, "utf8");
    if (data.includes(MARKERS.authAccountFields) && !data.includes("accountId:null,userId:null")) {
      return { path, status: "already-patched" };
    }

    let patched = data;
    if (!patched.includes(MARKERS.authAccountFields)) {
      patched = patched.replace(
        "planAtLogin:e.account?.type===`chatgpt`?e.account.planType:null}}",
        `planAtLogin:e.account?.type===\`chatgpt\`?e.account.planType:null,accountId:e.account?.type===\`chatgpt\`?e.account.accountId??null:null,userId:e.account?.type===\`chatgpt\`?e.account.userId??null:null${MARKERS.authAccountFields}}}`,
      );
    }

    patched = patched.replace(/accountId:null,userId:null(,computeResidency:[^,}]+)?,setAuthMethod:_/, (_match, residency) => {
      return `accountId:y.accountId??null,userId:y.userId??null${residency ?? ""},setAuthMethod:_`;
    });

    if (patched !== data) {
      writeFileSync(path, patched);
      return { path, status: "patched" };
    }
  }

  return { path: candidates[0] ?? null, status: candidates.length === 0 ? "not-found" : "pattern-not-found" };
}

function patchPluginsHookLoadingGate(assetsDir) {
  const candidates = jsFiles(assetsDir).filter((path) => {
    const data = readFileSync(path, "utf8");
    return data.includes(MARKERS.pluginsHookLoading) || (data.includes("availablePlugins") && data.includes("list-plugins"));
  });

  for (const path of candidates) {
    const data = readFileSync(path, "utf8");
    if (data.includes(MARKERS.pluginsHookLoading)) {
      return { path, status: "already-patched" };
    }

    const patched = data.replace(
      /([A-Za-z_$][\w$]*)=([A-Za-z_$][\w$]*)&&([A-Za-z_$][\w$]*)\.isLoading\|\|([A-Za-z_$][\w$]*)\.isLoading\|\|([A-Za-z_$][\w$]*)\.isLoading\|\|([A-Za-z_$][\w$]*)\.isLoading\|\|([A-Za-z_$][\w$]*)\.isLoading,/,
      (_match, loadingVar, rootsEnabled, rootsQuery, pluginsQuery, a, b, c) =>
        `${loadingVar}=${MARKERS.pluginsHookLoading}${rootsEnabled}&&${rootsQuery}.isLoading||${pluginsQuery}.isLoading,`,
    );

    if (patched !== data) {
      writeFileSync(path, patched);
      return { path, status: "patched" };
    }
  }

  return { path: candidates[0] ?? null, status: candidates.length === 0 ? "not-found" : "pattern-not-found" };
}

function patchPluginsPageLoadingGate(assetsDir) {
  const candidates = jsFiles(assetsDir).filter((path) => {
    const data = readFileSync(path, "utf8");
    return data.includes(MARKERS.pluginsPageLoading) || data.includes("list-plugin-catalog");
  });

  for (const path of candidates) {
    const data = readFileSync(path, "utf8");
    if (data.includes(MARKERS.pluginsPageLoading)) {
      return { path, status: "already-patched" };
    }

    const patched = data.replace(
      /([A-Za-z_$][\w$]*)=([A-Za-z_$][\w$]*)&&([A-Za-z_$][\w$]*)\.isLoading\|\|([A-Za-z_$][\w$]*)\.isLoading,/,
      (_match, loadingVar, rootsEnabled, rootsQuery, catalogQuery) =>
        `${loadingVar}=${MARKERS.pluginsPageLoading}${rootsEnabled}&&${rootsQuery}.isLoading||${catalogQuery}.isLoading,`,
    );

    if (patched !== data) {
      writeFileSync(path, patched);
      return { path, status: "patched" };
    }
  }

  return { path: candidates[0] ?? null, status: candidates.length === 0 ? "not-found" : "pattern-not-found" };
}

function patchWhamDesktopAuth(root) {
  const buildDir = join(root, ".vite", "build");
  if (!existsSync(buildDir)) {
    return { path: null, status: "not-found" };
  }

  const candidates = jsFiles(buildDir).filter((path) => /\/main-[^/]+\.js$/.test(path));

  for (const path of candidates) {
    const data = readFileSync(path, "utf8");
    if (data.includes(MARKERS.whamDesktopAuth)) {
      return { path, status: "already-patched" };
    }
    if (!data.includes("onBeforeSendHeaders")) continue;

    const helperAnchor = "var HJ=!1,UJ=new WeakSet;function WJ(){";
    if (!data.includes(helperAnchor)) continue;

    const helperInserted = data.replace(helperAnchor, `${whamDesktopAuthHelper()}${helperAnchor}`);
    const patched = helperInserted.replace(
      "let i=t.requestHeaders;r({requestHeaders:OJ({frame:t.frame,requestHeaders:i,url:t.url})?BJ(i,",
      "let i=codexBridgeWhamDesktopAuthHeaders(t.url,t.requestHeaders);r({requestHeaders:OJ({frame:t.frame,requestHeaders:i,url:t.url})?BJ(i,",
    );

    if (patched !== data) {
      writeFileSync(path, patched);
      return { path, status: "patched" };
    }
  }

  return { path: candidates[0] ?? null, status: candidates.length === 0 ? "not-found" : "pattern-not-found" };
}

function whamDesktopAuthHelper() {
  return [
    `function codexBridgeWhamSetHeader(e,t,n){let r=Object.keys(e).find(e=>e.toLowerCase()===t.toLowerCase());r!=null&&r!==t&&delete e[r],e[t]=n}`,
    `let codexBridgeWhamCache=null,codexBridgeWhamCacheAt=0;function codexBridgeWhamRead(){let e=Date.now();if(e-codexBridgeWhamCacheAt<15e3)return codexBridgeWhamCache;codexBridgeWhamCacheAt=e;try{let e=require("fs"),t=require("path"),n=require("os"),r=process.env.CODEX_HOME||t.join(n.homedir(),".codex"),i=JSON.parse(e.readFileSync(t.join(r,"auth.json"),"utf8"));if(i?.auth_mode!==\`chatgpt\`)return codexBridgeWhamCache=null;let a=i.tokens?.access_token;if(typeof a!==\`string\`||a.length===0)return codexBridgeWhamCache=null;return codexBridgeWhamCache={token:a,accountId:codexBridgeWhamAccountId(a,i)}}catch{return codexBridgeWhamCache=null}}`,
    `function codexBridgeWhamAccountId(e,t){try{let n=JSON.parse(Buffer.from(String(e).split(".")[1]??"","base64url").toString("utf8")),r=n?.["https://api.openai.com/auth"]?.chatgpt_account_id;return typeof r===\`string\`?r:typeof t?.tokens?.account_id===\`string\`?t.tokens.account_id:null}catch{return typeof t?.tokens?.account_id===\`string\`?t.tokens.account_id:null}}`,
    `function codexBridgeWhamDesktopAuthHeaders(e,t){try{let n=new URL(e);if(!((n.hostname===\`chatgpt.com\`||n.hostname===\`chat.openai.com\`)&&n.pathname.startsWith(\`/backend-api/wham/\`)))return t;let r=codexBridgeWhamRead();if(r==null)return t;let i={...t};return codexBridgeWhamSetHeader(i,\`Authorization\`,\`Bearer \${r.token}\`),r.accountId&&codexBridgeWhamSetHeader(i,\`ChatGPT-Account-Id\`,r.accountId),codexBridgeWhamSetHeader(i,\`originator\`,\`codex_desktop\`),i}catch{return t}}${MARKERS.whamDesktopAuth}`,
  ].join("");
}

function printResult(result) {
  for (const [name, item] of Object.entries(result)) {
    console.log(`[patch] ${name}: ${item.status}${item.path ? ` (${item.path})` : ""}`);
  }
}

function main() {
  const root = process.argv[2];
  if (!root) {
    console.error("Usage: patch-codex-desktop.mjs <extracted-codex-app-dir>");
    process.exit(2);
  }

  const result = patchExtractedCodexApp(root);
  printResult(result);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  main();
}

