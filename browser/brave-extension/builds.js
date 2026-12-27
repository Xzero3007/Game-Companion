// PoE 2 builds (MN, 2026-12-24): on a build's page on Mobalytics or
// poe.ninja, a small Game Companion button bottom right. "Send to Game
// Companion" hands the build to the planner: the page's Path of Building
// code, else the build file the page offers ("Download Build File"),
// caught instead of saved. When Game Companion's planner asks for an
// update it opens the page with #gc-update=<token>: then the same happens
// by itself and the tab closes again. Nothing is sent anywhere but to
// Game Companion on this PC; only what the page itself has is read (on
// poe.ninja also the code it serves for the page's own pob2:// link).
(() => {
  "use strict";
  const MOBALYTICS = /^https:\/\/(www\.)?mobalytics\.gg\/poe-2\/(builds\/[^/]+|profile\/[^/]+\/builds\/[^/]+)\/?$/;
  const NINJA = /^https:\/\/poe\.ninja\/poe2\/(builds|profile)\/([^/]+\/){0,4}character\/[^/]+(\/[^/]+)?\/?$/;
  const CODE = /eN[A-Za-z0-9_\-+/=]{200,}/;
  const looksLikeCode = (t) => typeof t === "string" && /^eN[A-Za-z0-9_\-+/=]{200,}$/.test(t.trim());
  // A code somewhere in a text (a field may hold more than the code).
  const codeIn = (t) => { const m = typeof t === "string" ? CODE.exec(t.replace(/\s+/g, "")) : null; return m ? m[0] : ""; };

  const here = () => location.origin + location.pathname.replace(/\/+$/, "");
  const site = () => (MOBALYTICS.test(here()) ? "mobalytics" : NINJA.test(here()) ? "ninja" : "");

  // The planner's request: taken from the address at once (the sites move
  // within the page and drop it), then taken out of the address.
  let ask = "";
  const asked = /^#gc-update=([0-9a-f]{16,32})$/.exec(location.hash);
  if (asked) {
    ask = asked[1];
    history.replaceState(history.state, "", location.pathname + location.search);
  }

  // What the page's own world saw (builds-page.js).
  let caughtCode = null; // { code, page }
  let copied = "";
  const waiters = { file: [], copied: [] };
  document.addEventListener("gc-build:code", (e) => { try { caughtCode = JSON.parse(e.detail); } catch (x) { } });
  document.addEventListener("gc-build:copied", (e) => { copied = e.detail; waiters.copied.splice(0).forEach((w) => w(e.detail)); });
  document.addEventListener("gc-build:file", (e) => waiters.file.splice(0).forEach((w) => w(e.detail)));
  document.addEventListener("gc-build:file-failed", () => waiters.file.splice(0).forEach((w) => w("")));
  const waitFor = (kind, ms) => new Promise((resolve) => {
    const done = (v) => { clearTimeout(timer); resolve(v); };
    const timer = setTimeout(() => { waiters[kind] = waiters[kind].filter((w) => w !== done); resolve(""); }, ms);
    waiters[kind].push(done);
  });

  // ------------------------------------------------------------ reading

  const STATE = "window.__PRELOADED_STATE__=";
  let firstPage = "";
  // Mobalytics: the code in the state the page came with (only for the
  // page it was loaded as), or in what the site fetched since.
  function mobalyticsCode() {
    if (caughtCode && caughtCode.page.replace(/\/+$/, "") === here()) return caughtCode.code;
    if (firstPage !== here()) return null; // moved within the site: unknown
    for (const script of document.querySelectorAll("script:not([src])")) {
      const text = (script.textContent || "").trimStart();
      if (!text.startsWith(STATE)) continue;
      const i = text.indexOf("\"pobCode\":\"");
      if (i < 0) return "";
      const start = i + 11, end = text.indexOf("\"", start);
      const code = text.slice(start, end);
      return looksLikeCode(code) ? code : "";
    }
    return "";
  }
  // A button of the page by its words.
  function button(words) {
    const all = document.querySelectorAll("button, a, [role=button]");
    for (const el of all) {
      const text = (el.textContent || "").replace(/\s+/g, " ").trim();
      if (words.test(text) && text.length < 60 && !el.closest("#gc-builds-host")) return el;
    }
    return null;
  }
  // The page's build: { code } or { file }, or { why }.
  async function readBuild() {
    if (site() === "mobalytics") {
      const code = mobalyticsCode();
      if (code === null) return { why: "The page was reached within the site: reload it (F5), then press again." };
      if (code) return { code: code };
      const download = button(/^download build file$/i);
      if (!download) return { why: "This page shows no Path of Building code and no build file." };
      document.documentElement.setAttribute("data-gc-catch", "");
      const got = waitFor("file", 10000);
      download.click();
      const text = await got;
      document.documentElement.removeAttribute("data-gc-catch");
      if (!text) return { why: "The build file could not be caught. Download it and use “Build file” in the planner instead." };
      return { file: text };
    }
    if (site() === "ninja") {
      // poe.ninja shows the code in a field under "Import code for Path of
      // Building" (MN's screenshot, 2026-12-24), with icon-only buttons.
      const shown = codeOnPage();
      if (shown) return { code: shown };
      if (looksLikeCode(copied)) return { code: copied };
      // The page's "open in Path of Building" link (pob2://poeninja/<id>):
      // poe.ninja serves that build's code at /poe2/pob/raw/<id>, as Path of
      // Building itself reads it. Same site, asked only on this click.
      const raw = await rawCode();
      if (raw) return { code: raw };
      const pob = button(/path of building|^pob\b|export to pob|copy pob/i);
      if (!pob) return { why: "No Path of Building code found on this page yet. Wait until it has loaded, then press again." };
      const got = waitFor("copied", 6000);
      pob.click();
      let code = await got;
      if (!code) {
        // Shown in a field instead of copied.
        for (const field of document.querySelectorAll("textarea, input")) {
          if (looksLikeCode(field.value)) { code = field.value.trim(); break; }
        }
      }
      return code ? { code: code } : { why: "poe.ninja gave no Path of Building code. Copy it there and use “Take what I copied” in the planner." };
    }
    return { why: "Not a build's page." };
  }
  // A Path of Building code the page shows: in a field, or as the text of
  // an element of its own.
  function codeOnPage() {
    const roots = [document];
    for (let i = 0; i < roots.length && i < 200; i++) {
      const root = roots[i];
      for (const field of root.querySelectorAll("input, textarea")) {
        const c = codeIn(field.value) || codeIn(field.getAttribute("value") || "");
        if (c) return c;
      }
      for (const el of root.querySelectorAll("[role=textbox], [contenteditable], code, pre, span, div, p")) {
        if (el.childElementCount > 3) continue;
        const c = codeIn(el.textContent || "");
        if (c) return c;
      }
      for (const el of root.querySelectorAll("*")) if (el.shadowRoot) roots.push(el.shadowRoot);
    }
    return "";
  }
  // The code poe.ninja serves for its pob2://poeninja/<id> link.
  async function rawCode() {
    const link = document.querySelector('a[href^="pob2://poeninja/"]');
    if (!link) return "";
    const id = link.getAttribute("href").slice("pob2://poeninja/".length);
    if (!/^[A-Za-z0-9_\-]+(\/[A-Za-z0-9_\-]+){0,5}$/.test(id) || id.length > 200) return "";
    try {
      const answer = await fetch("/poe2/pob/raw/" + id, { credentials: "omit", cache: "no-store" });
      if (!answer.ok) return "";
      const text = (await answer.text()).trim();
      return looksLikeCode(text) ? text : "";
    } catch (e) {
      return "";
    }
  }
  function title() {
    const h1 = document.querySelector("h1");
    const text = (h1 && h1.textContent) || document.title || "";
    return text.replace(/\s+/g, " ").replace(/\s*[|\-–]\s*(Mobalytics|poe\.ninja).*$/i, "").trim().slice(0, 120);
  }
  function send(build) {
    return new Promise((resolve) => {
      chrome.runtime.sendMessage({ gcBuild: Object.assign({ page: here(), name: title(), ask: ask || undefined }, build) }, (answer) => {
        if (chrome.runtime.lastError) resolve({ ok: false, error: chrome.runtime.lastError.message });
        else resolve(answer || { ok: false, error: "no answer" });
      });
    });
  }

  // ------------------------------------------------------------- button

  let panel = null;
  function show() {
    if (panel || !document.body) return;
    const host = document.createElement("div");
    host.id = "gc-builds-host";
    host.style.cssText = "position:fixed;right:16px;bottom:16px;z-index:2147483647;";
    const root = host.attachShadow({ mode: "closed" });
    root.innerHTML = `
      <style>
        .box{font:13px/1.35 Inter,system-ui,sans-serif;color:#e8e6ea;background:rgba(12,12,15,.94);border:1px solid #3a3740;padding:10px 12px;min-width:220px;max-width:320px}
        .head{font:700 11px/1 Rajdhani,system-ui,sans-serif;letter-spacing:1.5px;color:#e0a526;margin-bottom:8px}
        button{display:block;width:100%;margin-top:6px;padding:6px 10px;background:transparent;color:#e8e6ea;border:1px solid #e0a526;font:700 11px/1 Rajdhani,system-ui,sans-serif;letter-spacing:1.2px;text-transform:uppercase;cursor:pointer}
        button:hover{background:rgba(224,165,38,.14)}
        button[hidden]{display:none}
        .note{margin-top:8px;color:#b9b6bd}
        .note.bad{color:#d6453d}
        .note.good{color:#7fdc9a}
        .fold{position:absolute;top:4px;right:6px;width:auto;border:0;margin:0;padding:2px 4px;color:#8a8790}
      </style>
      <div class="box">
        <button class="fold" title="Hide">×</button>
        <div class="head">GAME COMPANION</div>
        <button class="send">Send to Game Companion</button>
        <button class="copy" hidden>Copy Path of Building code</button>
        <div class="note" hidden></div>
      </div>`;
    const note = root.querySelector(".note");
    const sendButton = root.querySelector(".send");
    const copyButton = root.querySelector(".copy");
    const setNote = (text, kind) => { note.hidden = !text; note.textContent = text; note.className = "note" + (kind ? " " + kind : ""); };
    panel = { setNote, sendButton, copyButton, host };
    root.querySelector(".fold").addEventListener("click", () => { host.remove(); panel = null; });
    sendButton.addEventListener("click", () => run(false));
    copyButton.addEventListener("click", async () => {
      const code = site() === "mobalytics" ? mobalyticsCode() : copied || codeOnPage();
      if (!code) return;
      try { await navigator.clipboard.writeText(code); setNote("Copied.", "good"); } catch (e) { setNote("Could not copy: " + e.message, "bad"); }
    });
    refresh();
    document.documentElement.appendChild(host);
  }
  function refresh() {
    if (!panel) return;
    const code = site() === "mobalytics" ? mobalyticsCode() : copied || codeOnPage();
    panel.copyButton.hidden = !code;
  }

  let running = false;
  async function run(auto) {
    if (running) return;
    running = true;
    if (panel) panel.setNote(auto ? "Game Companion asked for this build: reading…" : "Reading…", "");
    let build = await readBuild();
    // Asked by the planner: the page may still be loading.
    for (let i = 0; auto && build.why && i < 12; i++) {
      await new Promise((r) => setTimeout(r, 1500));
      build = await readBuild();
    }
    if (build.why) {
      running = false;
      if (panel) panel.setNote(build.why, "bad");
      return;
    }
    const answer = await send(build);
    running = false;
    if (!answer.ok) {
      if (panel) panel.setNote(/not found|not set up/i.test(answer.error || "") ? "Game Companion is not set up for Brave yet: open its planner once (or Settings → Streams → YouTube, “Play YouTube links from Brave here”)." : "Game Companion did not take it: " + (answer.error || "no answer"), "bad");
      return;
    }
    ask = "";
    if (panel) panel.setNote(answer.running ? "In Game Companion's planner now." : "Game Companion is not running: the build waits there until it starts.", "good");
    refresh();
  }

  function start() {
    firstPage = here();
    if (!site()) return;
    show();
    if (!ask) return;
    // Only a token Game Companion's planner issued makes the page act by
    // itself; any other is dropped.
    chrome.runtime.sendMessage({ gcAsked: ask }, (mine) => {
      if (chrome.runtime.lastError || mine !== true) { ask = ""; return; }
      run(true);
    });
  }
  // The sites move within the page: the button follows.
  let last = location.href;
  setInterval(() => {
    if (location.href === last) return;
    last = location.href;
    if (site()) { show(); refresh(); if (panel) panel.setNote("", ""); } else if (panel) { panel.host.remove(); panel = null; }
  }, 1000);
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", start, { once: true });
  else start();
})();
