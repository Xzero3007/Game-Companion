// PoE 2 builds (MN, 2026-12-24): runs in the page's own world on
// Mobalytics and poe.ninja, before the site's scripts. It only listens:
// what the site itself fetches, copies or saves passes untouched, and
// builds.js (the extension's side) is told about a build in it. Only while
// builds.js asks (the attribute data-gc-catch on <html>) a build file the
// page saves is kept from going to the downloads and handed over instead.
(() => {
  "use strict";
  const say = (kind, text) => {
    if (typeof text === "string" && text.length > 0 && text.length < 4 * 1024 * 1024) {
      document.dispatchEvent(new CustomEvent("gc-build:" + kind, { detail: text }));
    }
  };
  const catching = () => document.documentElement.hasAttribute("data-gc-catch");
  const looksLikeCode = (t) => typeof t === "string" && /^eN[A-Za-z0-9_\-+/=]{200,}$/.test(t.trim());

  // A Path of Building code anywhere in an answer of the site (Mobalytics
  // keeps it as "pobCode" in a build's document).
  const findCode = (value, depth) => {
    if (!value || typeof value !== "object" || depth > 14) return "";
    if (typeof value.pobCode === "string" && looksLikeCode(value.pobCode)) return value.pobCode.trim();
    for (const key of Object.keys(value)) {
      const found = findCode(value[key], depth + 1);
      if (found) return found;
    }
    return "";
  };

  const siteFetch = window.fetch;
  window.fetch = function (input, init) {
    const answer = siteFetch.call(this, input, init);
    const url = typeof input === "string" ? input : input instanceof URL ? input.href : (input && input.url) || "";
    if (/graphql|\/api\//i.test(url)) {
      answer.then((r) => r.clone().text()).then((text) => {
        if (text.indexOf("pobCode") < 0) return;
        const code = findCode(JSON.parse(text), 0);
        if (code) say("code", JSON.stringify({ code: code, page: location.origin + location.pathname }));
      }).catch(() => {});
    }
    return answer;
  };

  // What the site copies (poe.ninja's "Path of Building" button).
  if (navigator.clipboard && navigator.clipboard.writeText) {
    const siteWrite = navigator.clipboard.writeText.bind(navigator.clipboard);
    navigator.clipboard.writeText = function (text) {
      if (looksLikeCode(text)) say("copied", String(text).trim());
      return siteWrite(text);
    };
  }

  // Files the page makes: kept by their address until saved.
  const blobs = new Map();
  const siteObjectUrl = URL.createObjectURL;
  URL.createObjectURL = function (object) {
    const url = siteObjectUrl.call(URL, object);
    if (object instanceof Blob && object.size < 4 * 1024 * 1024) {
      blobs.set(url, object);
      if (blobs.size > 20) blobs.delete(blobs.keys().next().value);
    }
    return url;
  };
  const isBuildFile = (a) => {
    const name = (a.getAttribute("download") || "").toLowerCase();
    return a.hasAttribute("download") && (name.endsWith(".build") || name.endsWith(".json") || name === "");
  };
  // Hands the file over; true when it was taken (the download is left out).
  const take = (a) => {
    if (!catching() || !isBuildFile(a)) return false;
    const blob = blobs.get(a.href);
    const read = blob ? blob.text() : a.origin === location.origin ? siteFetch.call(window, a.href, { credentials: "include" }).then((r) => r.text()) : null;
    if (!read) return false;
    read.then((text) => say("file", text)).catch(() => say("file-failed", "1"));
    return true;
  };
  const siteClick = HTMLAnchorElement.prototype.click;
  HTMLAnchorElement.prototype.click = function () {
    if (take(this)) return;
    return siteClick.call(this);
  };
  document.addEventListener("click", (event) => {
    const a = event.target instanceof Element ? event.target.closest("a[download]") : null;
    if (a && take(a)) {
      event.preventDefault();
      event.stopImmediatePropagation();
    }
  }, true);
})();
