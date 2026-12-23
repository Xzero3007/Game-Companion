// poe.ninja's PoE 2 currency prices (MN, 2026-11-15: on by default, can be
// switched off). One request per league, kept 30 minutes, asked only when
// an item is checked: the currency exchange's overview
//   https://poe.ninja/poe2/api/economy/exchange/current/overview?league=<league>&type=Currency
// which answers { core: { rates: { exalted, chaos }, primary: "divine" },
// lines: [{ id, primaryValue (in divines), sparkline: { totalChange } }],
// items: [{ id, name }] } (MN's copy of 2026-11-15, Runes of Aldur).
// The ids are the trade site's currency ids ("exalted", "annul" …).
import { host } from "./shims/host";

const KEEP_MS = 30 * 60 * 1000;
const RETRY_MS = 4 * 60 * 1000;

interface Table {
  league: string;
  at: number;
  exalted: number; // exalted orbs per divine
  chaos: number;
  // `spark`: poe.ninja's last days, each the change in percent since the first.
  // `volume`: how much of it changed hands, in divines.
  byId: Record<string, { div: number; change: number | null; name: string; spark: number[]; volume: number }>;
  byName: Record<string, string>;
}

let table: Table | null = null;
let asking: Promise<Table | null> | null = null;
let askedLeague = "";
let failedAt = 0;
export let lastError = "";

/** Reads poe.ninja's answer (exported for the tests). */
export function readOverview(league: string, text: string): Table {
  const d = JSON.parse(text);
  const rates = (d && d.core && d.core.rates) || {};
  const t: Table = { league, at: Date.now(), exalted: Number(rates.exalted) || 0, chaos: Number(rates.chaos) || 0, byId: {}, byName: {} };
  const names: Record<string, string> = {};
  const items = (d && d.items) || [];
  for (let i = 0; i < items.length; i++) if (items[i] && items[i].id) names[items[i].id] = String(items[i].name || "");
  const lines = (d && d.lines) || [];
  for (let i = 0; i < lines.length; i++) {
    const l = lines[i];
    if (!l || !l.id || typeof l.primaryValue !== "number") continue;
    const change = l.sparkline && typeof l.sparkline.totalChange === "number" ? l.sparkline.totalChange : null;
    const spark: number[] = [];
    const data = l.sparkline && Array.isArray(l.sparkline.data) ? l.sparkline.data : [];
    for (let k = 0; k < data.length && k < 30; k++) if (typeof data[k] === "number" && isFinite(data[k])) spark.push(data[k]);
    t.byId[l.id] = { div: l.primaryValue, change, name: names[l.id] || "", spark, volume: Number(l.volumePrimaryValue) || 0 };
    if (names[l.id]) t.byName[names[l.id]] = l.id;
  }
  if (!t.byId.divine) t.byId.divine = { div: 1, change: null, name: "Divine Orb", spark: [], volume: 0 };
  if (!t.exalted || !Object.keys(t.byId).length) throw new Error("poe.ninja sent no prices");
  return t;
}

/** The league's prices, from memory or asked (null when it fails). */
export function load(league: string): Promise<Table | null> {
  const now = Date.now();
  if (table && table.league === league && now - table.at < KEEP_MS) return Promise.resolve(table);
  if (asking && askedLeague === league) return asking;
  if (askedLeague === league && now - failedAt < RETRY_MS) return Promise.resolve(table && table.league === league ? table : null);
  askedLeague = league;
  const url = "https://poe.ninja/poe2/api/economy/exchange/current/overview?league=" + encodeURIComponent(league) + "&type=Currency";
  asking = host.request(url, "GET", "").then((r) => {
    if (r.status !== 200) throw new Error("poe.ninja answered " + r.status);
    table = readOverview(league, r.body);
    lastError = "";
    return table;
  }).catch((e: any) => {
    failedAt = Date.now();
    lastError = String((e && e.message) || e);
    host.log("poe.ninja: " + lastError);
    return table && table.league === league ? table : null;
  }).then((t) => { asking = null; return t; });
  return asking;
}

/** The prices as they are now, without asking (null if not there). */
export function known(league: string): Table | null {
  return table && table.league === league ? table : null;
}

/**
 * A price in exalted orbs, or in divines from one divine up (as poe.ninja
 * and EE2 show it); null when a currency is not known or is the same.
 */
export function normalised(t: Table | null, amount: number, currency: string): { amount: number; currency: string } | null {
  if (!t || !(amount > 0)) return null;
  const v = t.byId[currency];
  if (!v) return null;
  const div = amount * v.div;
  const out = div >= 1 ? { amount: div, currency: "divine" } : { amount: div * t.exalted, currency: "exalted" };
  return out.currency === currency ? null : out;
}

/** poe.ninja's price of one currency item by its name, if it is listed. */
export function priceOf(t: Table | null, name: string): any {
  if (!t) return null;
  const id = t.byName[name];
  const v = id ? t.byId[id] : null;
  if (!v) return null;
  return { id, div: v.div, exalted: v.div * t.exalted, chaos: v.div * t.chaos, change: v.change, league: t.league };
}

/**
 * A price in the three currencies people count in (MN, 2026-12-21: "bei
 * allen drei Werten die jeweiligen anderen Umrechnungen daneben"): chaos,
 * exalted and divine orbs, without the one it is in. Empty when unknown.
 */
export function inAll(t: Table | null, amount: number, currency: string): Array<{ amount: number; currency: string }> {
  if (!t || !(amount > 0)) return [];
  const v = t.byId[currency];
  if (!v) return [];
  const div = amount * v.div;
  const all = [
    { amount: div * t.chaos, currency: "chaos" },
    { amount: div * t.exalted, currency: "exalted" },
    { amount: div, currency: "divine" },
  ];
  return all.filter((x) => x.currency !== currency && x.amount > 0);
}

/**
 * The whole table for the rates page: every currency with its worth in
 * the three, its change and its last days, dearest first.
 */
export function rows(t: Table | null): any {
  if (!t) return null;
  const list = Object.keys(t.byId).map((id) => {
    const v = t.byId[id];
    return { id, name: v.name || id, divine: v.div, exalted: v.div * t.exalted, chaos: v.div * t.chaos, change: v.change, spark: v.spark, volume: v.volume };
  });
  list.sort((a, b) => b.divine - a.divine);
  return { league: t.league, at: t.at, exalted: t.exalted, chaos: t.chaos, list };
}

// The other lists of the same overview (MN, 2026-12-23): runes, emotions,
// uncut gems, for the Reference window, an uncut gem's price and "Worth
// holding". Each asked only when something shows it, kept 30 minutes.
export const TYPES = ["Currency", "Runes", "SoulCores", "Idols", "Delirium", "UncutGems", "Essences", "Ritual", "Abyss"];
const others: Record<string, { at: number; league: string; table: Table | null; asking: Promise<Table | null> | null }> = {};

/** One list of the league's overview (null when it fails). */
export function list(league: string, type: string): Promise<Table | null> {
  if (type === "Currency") return load(league);
  if (TYPES.indexOf(type) < 0) return Promise.resolve(null);
  const now = Date.now();
  let o = others[type];
  if (o && o.league === league) {
    if (o.asking) return o.asking;
    if (now - o.at < (o.table ? KEEP_MS : RETRY_MS)) return Promise.resolve(o.table);
  }
  o = others[type] = { at: now, league, table: null, asking: null };
  const url = "https://poe.ninja/poe2/api/economy/exchange/current/overview?league=" + encodeURIComponent(league) + "&type=" + type;
  o.asking = host.request(url, "GET", "").then((r) => {
    if (r.status !== 200) throw new Error("poe.ninja answered " + r.status);
    o.table = readOverview(league, r.body);
    return o.table;
  }).catch((e: any) => {
    lastError = String((e && e.message) || e);
    host.log("poe.ninja " + type + ": " + lastError);
    return null;
  }).then((t) => { o.asking = null; o.at = Date.now(); return t; });
  return o.asking;
}

/**
 * Whether to keep something or sell it, from its last days: `word` is
 * "hold", "sell" or "" and `why` says it plainly. The volume decides
 * whether the price can be had at all.
 */
export function holding(change: number | null, spark: number[], volume: number): { word: string; why: string; rank: number } {
  const n = spark.length;
  const trade = volume >= 300 ? "sells at once" : volume >= 30 ? "sells within a while" : "hardly traded";
  if (change === null || n < 4) return { word: "", why: "too few days to tell", rank: -1000 };
  const now = 100 + spark[n - 1];
  let top = 0;
  for (let i = 0; i < n; i++) top = Math.max(top, 100 + spark[i]);
  const lately = (now / Math.max(1, 100 + spark[n - 3]) - 1) * 100;
  const off = (1 - now / Math.max(1, top)) * 100;
  if (volume < 30) return { word: "", why: (change >= 3 ? "rising, but " : change <= -3 ? "falling, " : "") + trade, rank: -500 + Math.max(-100, Math.min(100, change)) };
  const weight = Math.min(3, Math.log(volume) / Math.LN10);
  if (change >= 5 && off < 12 && lately > -5) return { word: "hold", why: "rising, " + trade, rank: 500 + Math.min(300, change) * weight / 3 };
  if (change >= 5 && lately <= -5) return { word: "sell", why: "was higher, falling again: sell now", rank: 100 - off };
  if (change <= -5 && lately > 5) return { word: "", why: "low, but rising again", rank: 200 + lately };
  if (change <= -5) return { word: "sell", why: "falling: sell now", rank: Math.max(-100, change) };
  return { word: "", why: "steady, " + trade, rank: 150 + change };
}
