// The TV sync server's admin page: profiles and their devices. Talks only
// to this server (`/v1/me`, `/v1/admin/...`) with the admin key typed in;
// the key is kept for this browser tab only (sessionStorage).
"use strict";

const $ = (id) => document.getElementById(id);
let key = "";
try { key = sessionStorage.getItem("gc-tv-sync-key") || ""; } catch (_) {}

function el(tag, props, ...children) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(props || {})) {
    if (k === "on") for (const [ev, f] of Object.entries(v)) e.addEventListener(ev, f);
    else if (k === "class") e.className = v;
    else if (v !== undefined && v !== null && v !== false) e.setAttribute(k, v === true ? "" : v);
  }
  for (const c of children.flat()) if (c !== null && c !== undefined && c !== false) e.append(c);
  return e;
}

async function call(method, path, body) {
  const r = await fetch(path, {
    method,
    headers: Object.assign({ Authorization: "Bearer " + key }, body ? { "Content-Type": "application/json" } : {}),
    body: body ? JSON.stringify(body) : undefined,
    cache: "no-store",
    credentials: "omit",
    referrerPolicy: "no-referrer",
  });
  let data = {};
  try { data = await r.json(); } catch (_) {}
  if (!r.ok) throw new Error(data.error || "the server answered " + r.status);
  return data;
}

function showError(msg) {
  $("error").textContent = msg || "";
  $("error").hidden = !msg;
}

function date(secs) {
  return secs ? new Date(secs * 1000).toLocaleDateString() : "";
}

async function signIn() {
  $("signin-error").hidden = true;
  try {
    const me = await call("GET", "/v1/me");
    if (!me.admin) throw new Error("This key belongs to " + me.profile + " / " + me.device + " and has no admin right.");
    try { sessionStorage.setItem("gc-tv-sync-key", key); } catch (_) {}
    $("who").textContent = "Signed in as " + me.device + " (" + me.name + ").";
    $("signin").hidden = true;
    $("app").hidden = false;
    $("signout").hidden = false;
    await load();
  } catch (e) {
    key = "";
    try { sessionStorage.removeItem("gc-tv-sync-key"); } catch (_) {}
    $("signin-error").textContent = e.message;
    $("signin-error").hidden = false;
    $("signin").hidden = false;
    $("app").hidden = true;
  }
}

async function load() {
  try {
    const data = await call("GET", "/v1/admin/profiles");
    showError("");
    $("profiles").replaceChildren(...data.profiles.map(profilePanel));
    showUpdateKeys(data.updateKeys || [], data.profiles);
    loadApps();
    loadGadgetbridge();
  } catch (e) {
    showError(e.message);
  }
}

// The phone apps' updates the server keeps (fetched from GitHub with the token).
async function loadApps() {
  try {
    const data = await call("GET", "/v1/admin/apps");
    $("apps-fetch").disabled = !data.configured || data.running;
    $("apps-note").textContent = data.configured
      ? (data.running ? "Looking on GitHub…" : "Looked for every 30 minutes.")
      : "Off: set GC_TV_SYNC_GITHUB_TOKEN (a read-only token for the phone apps' repo) in the container's settings.";
    $("apps").replaceChildren(...data.apps.map((a) => el("li", {},
      el("span", { class: "name" }, a.app === "tv" ? "TV" : a.app === "micik" ? "Micik" : a.app === "kartal" ? "Kartal" : a.app === "gadgetbridge" ? "Gadgetbridge" : ({ aufgaben: "Aufgaben", hub: "Hub", ki: "KI", uebersetzer: "Übersetzer", wobinich: "Wo bin ich?" })[a.app] || a.app),
      el("span", {}, a.versionCode ? a.versionName + " (" + a.versionCode + ")" : "nothing fetched yet"),
      el("span", { class: "small" }, a.fetched ? "fetched " + date(a.fetched) : ""),
      el("span", { class: "small" }, a.tried ? "looked " + new Date(a.tried * 1000).toLocaleTimeString() : ""),
      a.error ? el("span", { class: "error" }, a.error) : null,
    )));
    $("maps-note").textContent = data.maps === null
      ? "Maps: no folder. Mount the maps' public folder read-only as /karten."
      : "Maps for \"Wo bin ich?\": " + data.maps + (data.maps === 1 ? " region." : " regions.");
    if (data.running) setTimeout(loadApps, 3000);
  } catch (e) {
    $("apps-note").textContent = e.message;
  }
}

// Keys that read the apps' updates and the maps, nothing else.
function showUpdateKeys(keys, profiles) {
  const may = (k) => {
    const s = el("select", { "aria-label": "Health data from " + k.name, on: { change: () => act("POST", "/v1/admin/update-key/health", { name: k.name, profile: s.value }) } },
      el("option", { value: "" }, "No health data"),
      ...profiles.map((p) => el("option", { value: p.id }, "Drops off health data for " + p.name)));
    s.value = k.health || "";
    return s;
  };
  $("update-keys").replaceChildren(...keys.map((k) => el("li", {},
    el("span", { class: "name" }, k.name),
    el("span", { class: "tag" }, k.health ? "UPDATES + HEALTH DATA" : "UPDATES ONLY"),
    may(k),
    el("span", { class: "small" }, date(k.added)),
    el("span", { class: "actions" },
      el("button", { type: "button", class: "danger", on: { click: () => act("POST", "/v1/admin/update-key/remove", { name: k.name }) } }, "Remove")),
  )));
  if (!keys.length) $("update-keys").append(el("li", { class: "small" }, "No update keys yet."));
}

function megabytes(bytes) {
  return bytes < 1024 * 1024 ? Math.ceil(bytes / 1024) + " KB" : (bytes / (1024 * 1024)).toFixed(1) + " MB";
}

// The newest Gadgetbridge database each phone sent (PUT /v1/gadgetbridge/db).
async function loadGadgetbridge() {
  try {
    const data = await call("GET", "/v1/admin/gadgetbridge");
    $("gb-key").value = data.line;
    $("gb-note").textContent = data.devices.length
      ? "The newest database per device; the 6 before it are kept too."
      : "No phone has sent Gadgetbridge data yet.";
    $("gb").replaceChildren(...data.devices.map((d) => el("li", {},
      el("span", { class: "name" }, d.profile + " / " + d.device),
      el("span", {}, megabytes(d.size)),
      el("span", { class: "small" }, d.time ? "sent " + new Date(d.time * 1000).toLocaleString() : ""),
      el("span", { class: "small" }, d.kept + " kept"),
    )));
  } catch (e) {
    $("gb-note").textContent = e.message;
  }
}

// Plain http has no navigator.clipboard, so the old way is the fallback.
$("gb-line").addEventListener("submit", async (e) => {
  e.preventDefault();
  $("gb-key").select();
  try {
    await navigator.clipboard.writeText($("gb-key").value);
  } catch {
    document.execCommand("copy");
  }
});

$("apps-fetch").addEventListener("click", async () => {
  try {
    await call("POST", "/v1/admin/apps/fetch", {});
    setTimeout(loadApps, 1500);
  } catch (e) {
    showError(e.message);
  }
});

// Runs an admin call, shows what went wrong, and reloads the list.
async function act(method, path, body) {
  try {
    const r = await call(method, path, body);
    await load();
    return r;
  } catch (e) {
    showError(e.message);
    return null;
  }
}

function pairBox(device, r, done, hint) {
  const parts = [
    el("div", { class: "text" },
      el("h2", {}, "NEW KEY FOR " + device.toUpperCase()),
      el("p", { class: "hint" }, hint || "Shown only now. On the phone, scan the code. In Game Companion, paste the address and the key (Settings → Streams → Sync)."),
      el("div", { class: "small" }, "Key"),
      el("code", {}, r.key),
      r.link ? el("div", { class: "small" }, "Pairing link") : null,
      r.link ? el("code", {}, r.link) : null,
      el("div", { class: "actions" },
        el("button", { type: "button", on: { click: () => navigator.clipboard && navigator.clipboard.writeText(r.key) } }, "Copy key"),
        el("button", { type: "button", class: "ghost", on: { click: done } }, "Done")),
    ),
  ];
  if (r.qr) parts.unshift(el("img", { alt: "Pairing code", src: "data:image/svg+xml;charset=utf-8," + encodeURIComponent(r.qr) }));
  return el("div", { class: "pair" }, parts);
}

function profilePanel(p) {
  const panel = el("section", { class: "panel" });
  const extra = el("div");

  const rename = () => {
    const input = el("input", { value: p.name, maxlength: "60", "aria-label": "Display name" });
    const form = el("form", { on: { submit: (e) => { e.preventDefault(); act("POST", "/v1/admin/profile/rename", { id: p.id, name: input.value }); } } },
      input, el("button", { type: "submit" }, "Save"), el("button", { type: "button", class: "ghost", on: { click: () => extra.replaceChildren() } }, "Cancel"));
    extra.replaceChildren(form);
    input.focus();
  };

  const remove = () => {
    const input = el("input", { placeholder: p.id, spellcheck: "false", "aria-label": "Profile id to confirm" });
    const box = el("div", { class: "confirm" },
      el("p", { class: "hint" }, "Removes " + p.name + ", its " + p.devices.length + " device keys and its records. A copy of the records is kept in the server's exports folder. Type the id to confirm:"),
      el("form", { on: { submit: async (e) => {
        e.preventDefault();
        const r = await act("POST", "/v1/admin/profile/remove", { id: p.id, confirm: input.value });
        if (r && r.export) $("who").textContent = "Removed " + p.id + "; its records are kept as exports/" + r.export + ".";
      } } },
        input, el("button", { type: "submit", class: "danger" }, "Remove profile"), el("button", { type: "button", class: "ghost", on: { click: () => extra.replaceChildren() } }, "Cancel")));
    extra.replaceChildren(box);
    input.focus();
  };

  const exportIt = async () => {
    try {
      const data = await call("GET", "/v1/admin/export?profile=" + encodeURIComponent(p.id));
      const url = URL.createObjectURL(new Blob([JSON.stringify(data, null, 2)], { type: "application/json" }));
      const a = el("a", { href: url, download: "tv-sync-" + p.id + ".json" });
      document.body.append(a);
      a.click();
      a.remove();
      setTimeout(() => URL.revokeObjectURL(url), 1000);
    } catch (e) {
      showError(e.message);
    }
  };

  const devices = el("ul", { class: "devices" }, p.devices.map((d) => el("li", {},
    el("span", { class: "name" }, d.name),
    d.me ? el("span", { class: "tag you" }, "THIS KEY") : null,
    d.admin ? el("span", { class: "tag" }, "ADMIN") : null,
    el("span", { class: "small" }, date(d.added)),
    el("span", { class: "actions" },
      el("button", { type: "button", class: "ghost", disabled: d.me && d.admin, on: { click: () => act("POST", "/v1/admin/device/admin", { profile: p.id, name: d.name, on: !d.admin }) } }, d.admin ? "Take admin" : "Make admin"),
      el("button", { type: "button", class: "danger", disabled: d.me, on: { click: () => act("POST", "/v1/admin/device/remove", { profile: p.id, name: d.name }) } }, "Remove")),
  )));
  if (!p.devices.length) devices.append(el("li", { class: "small" }, "No devices yet."));

  const name = el("input", { placeholder: "New device, e.g. Phone", maxlength: "64", "aria-label": "Device name" });
  const admin = el("input", { type: "checkbox" });
  const addForm = el("form", { on: { submit: async (e) => {
    e.preventDefault();
    const device = name.value.trim();
    const r = await act("POST", "/v1/admin/device/add", { profile: p.id, name: device, admin: admin.checked, url: $("address").value.trim() });
    if (r && r.key) {
      // The list was drawn again: show the key in the new panel.
      const fresh = [...$("profiles").children].find((s) => s.dataset.id === p.id);
      if (fresh) fresh.querySelector(".extra").replaceChildren(pairBox(device, r, () => load()));
    }
  } } }, name, el("label", { class: "check" }, admin, "Admin"), el("button", { type: "submit" }, "Add device"));

  panel.dataset.id = p.id;
  extra.className = "extra";
  panel.append(
    el("div", { class: "head" },
      el("h3", {}, p.name),
      el("button", { type: "button", class: "ghost", on: { click: rename } }, "Rename"),
      el("button", { type: "button", class: "ghost", on: { click: exportIt } }, "Export"),
      el("button", { type: "button", class: "danger", disabled: p.devices.some((d) => d.me), on: { click: remove } }, "Remove")),
    el("div", { class: "meta" }, "id " + p.id + " · " + p.records + " records" + (p.created ? " · since " + date(p.created) : "")),
    devices,
    addForm,
    extra,
  );
  return panel;
}

$("signin-form").addEventListener("submit", (e) => {
  e.preventDefault();
  key = $("key").value.trim();
  $("key").value = "";
  signIn();
});

$("signout").addEventListener("click", () => {
  key = "";
  try { sessionStorage.removeItem("gc-tv-sync-key"); } catch (_) {}
  $("profiles").replaceChildren();
  $("new-update-key-box").replaceChildren();
  $("app").hidden = true;
  $("signout").hidden = true;
  $("signin").hidden = false;
});

$("new-profile").addEventListener("submit", async (e) => {
  e.preventDefault();
  const f = e.target;
  const r = await act("POST", "/v1/admin/profile/add", { id: f.elements.namedItem("id").value.trim(), name: f.elements.namedItem("name").value.trim() });
  if (r) f.reset();
});

$("new-update-key").addEventListener("submit", async (e) => {
  e.preventDefault();
  const f = e.target;
  const name = f.elements.namedItem("name").value.trim();
  const r = await act("POST", "/v1/admin/update-key/add", { name, url: $("address").value.trim() });
  if (!r || !r.key) return;
  f.reset();
  const box = $("new-update-key-box");
  box.replaceChildren(pairBox(name, r, () => box.replaceChildren(), "Shown only now. For the hub app on the phone. It reads app updates and the maps, nothing else."));
});

$("address").value = location.origin;
if (key) signIn();
