// Game Companion's door into Exiled Exchange 2's price check (MIT,
// github.com/Kvan7/Exiled-Exchange-2): EE2's own parser, filters and trade
// requests, bundled by build.mjs into qml/poe2/ee2kit.js. Only this file
// and shims/ are Game Companion's; everything under @/ is EE2's unchanged
// (apart from the few patches build.mjs lists).
import { setHost, HostApi, host as gcHost } from "./shims/host";
import { setLanguage, setLeague, AppConfig } from "./shims/config";
import * as Data from "@/assets/data";
import { tradeUniques } from "@/web/background/TradeData";
import { parseClipboard, ParsedItem, ItemRarity, ItemCategory } from "@/parser";
import { createPresets } from "@/web/price-check/filters/create-presets";
import type { FilterPreset, ItemFilters, StatFilter } from "@/web/price-check/filters/interfaces";
import { apiToSatisfySearch } from "@/web/price-check/trade/common";
import { execBulkSearch } from "@/web/price-check/trade/pathofexile-bulk";
import {
  CATEGORY_TO_TRADE_ID,
  createTradeRequest,
  requestTradeResultList,
  requestResults,
  PricingResult,
} from "@/web/price-check/trade/pathofexile-trade";
import { RATE_LIMIT_RULES, adjustRateLimits, getTradeEndpoint, preventQueueCreation } from "@/web/price-check/trade/common";
import { RateLimiter } from "@/web/price-check/trade/RateLimiter";
import { Host } from "@/web/background/IPC";
import { useLeagues } from "@/web/background/Leagues";
import { useI18n } from "./shims/i18n";
import * as Ninja from "./ninja";
import * as Value from "./value";
import { propAt20Quality, QUALITY_STATS } from "@/parser/calc-q20";

// The languages whose data Game Companion ships, told apart by the copied
// text's first line (as EE2's own LANGUAGE_DETECTOR does).
const LANGUAGES = [
  { lang: "en", itemClass: "Item Class: ", rarity: "Rarity: " },
  { lang: "de", itemClass: "Gegenstandsklasse: ", rarity: "Seltenheit: " },
];

let loaded = "";

/** Game Companion's price check settings (Settings → Plugins → PoE 2). */
export interface Prefs {
  searchStatRange: number; // min = value − N % (EE2's default 10)
  fillMax: boolean; // max = value + N % too
  defaultAllSelected: boolean;
  smartInitialSearch: boolean; // uniques and the like search at once
  listingType: string; // "securable" (instant buyout), "available" (in person), "any"
  currency: string; // "" (any), "exalted", "divine", "chaos"
  collapseListings: "app" | "api";
  showSeller: "account" | "ign" | "";
  accountName: string;
  ninja: boolean; // poe.ninja's prices (on by default)
}
const prefs: Prefs = {
  searchStatRange: 10,
  fillMax: false,
  defaultAllSelected: false,
  smartInitialSearch: true,
  listingType: "securable",
  currency: "",
  collapseListings: "app",
  showSeller: "account",
  accountName: "",
  ninja: true,
};
/** poe.ninja's prices for the search being shown (null when off or not there). */
let ninjaNow: any = null;
/** Takes the settings over (missing ones keep EE2's defaults). */
export function setPrefs(p: Partial<Prefs>) {
  for (const k in p) if ((p as any)[k] !== undefined && k in prefs) (prefs as any)[k] = (p as any)[k];
  const w = AppConfig("price-check");
  w.searchStatRange = prefs.searchStatRange;
  w.collapseListings = prefs.collapseListings;
  w.defaultAllSelected = prefs.defaultAllSelected;
  w.smartInitialSearch = prefs.smartInitialSearch;
  AppConfig().accountName = prefs.accountName;
}
let leaguesLoaded = false;

/** poe.ninja's answer read as the kit does (for the tests). */
export const ninjaRead = Ninja.readOverview;
export const ninjaNorm = Ninja.normalised;
export const ninjaAll = Ninja.inAll;
/** The estimate's own steps (for the tests). */
export const estimate = Value;

export function setup(h: HostApi) {
  setHost(h);
}

/** The language of a copied text, or "" when it is no item of a known one. */
export function languageOf(text: string): string {
  const lines = String(text || "").split(/\r?\n/);
  for (const l of LANGUAGES) {
    for (const line of lines.slice(0, 2)) {
      if (line.indexOf(l.itemClass) === 0 || line.indexOf(l.rarity) === 0) return l.lang;
    }
  }
  return "";
}

/** Whether a text looks like an item copied in the game (Ctrl+C). */
export function looksLikeItem(text: string): boolean {
  return languageOf(text) !== "" && String(text).indexOf("--------") > 0;
}

let loading: Promise<void> | null = null;
async function load(lang: string) {
  // Calls that come while the data is being read wait for it: each used to
  // read it all again (twenty pictures asked at once took 40 s).
  while (loading) await loading;
  if (loaded === lang) return;
  loading = (async () => {
    setLanguage(lang);
    if (!loaded) await Data.init(lang);
    else await Data.loadForLang(lang);
    loaded = lang;
  })();
  try {
    await loading;
  } finally {
    loading = null;
  }
}

/** The trade site's leagues (asked once), and the chosen one. */
export async function leagues(chosen: string): Promise<{ list: Array<{ id: string; text: string }>; selected: string; error: string }> {
  const l = useLeagues();
  if (chosen) setLeague(chosen);
  if (!leaguesLoaded || l.error.value) {
    await l.load();
    leaguesLoaded = !l.error.value;
  }
  // A saved league that the trade site lists stays chosen: EE2's load()
  // replaced it by the list's third entry when its computed selectedId read
  // stale (QA, 0.8.45: "Runes of Aldur" became Standard).
  const all = l.list.value;
  const listed = all.some((x) => x.id === chosen);
  let selected = chosen && listed ? chosen : l.selectedId.value || "";
  // A saved league the trade site no longer lists (the last one ended) is
  // replaced as EE2's load() does on its first ask: the list's third entry
  // (the new challenge league), else the first (QA, 0.8.96: "Runes of Aldur"
  // stayed chosen after 1.0 and every search went to it).
  if (all.length && !all.some((x) => x.id === selected)) selected = all[all.length > 2 ? 2 : 0].id;
  if (selected) setLeague(selected);
  return {
    list: all.map((x) => ({ id: x.id, text: x.text })),
    selected,
    error: l.error.value || "",
  };
}

interface Checked {
  item: ParsedItem;
  presets: { active: string; presets: FilterPreset[] };
  run: number;
  league: string;
  /** How many of the "at least N of these" mods are asked for. */
  anyMin: number;
  /** The same for choice groups 2 and 3. */
  setMins?: Record<number, number>;
  /** The uniques an unidentified unique can be (empty when it is known). */
  choices: Data.BaseType[];
  /** Made from a chosen base instead of a copied item (the search from nothing). */
  blank?: boolean;
  /** Which corruption is asked for: "no", "any", "yes" or "twice". */
  corrupt?: string;
  /** Only this base ("exact") or any base of its kind. */
  exact?: boolean;
  /** The base values asked for on a search from nothing, by the trade site's key. */
  values?: Record<string, { min: number | null; max: number | null }>;
  /** Leave Sanctified items out of the search (they can no longer be changed). */
  noSanct?: boolean;
  /** Fractured items left out (a fractured mod can never be changed). */
  noFract?: boolean;
}
let current: Checked | null = null;
const nots = new WeakMap<FilterPreset, StatFilter[]>();

function preset(c: Checked): FilterPreset {
  return c.presets.presets.find((p) => p.id === c.presets.active)!;
}

/**
 * Reads a copied item and makes EE2's filters for it. Resolves to the
 * view (`view`) or { error }.
 */
export async function check(text: string, league: string): Promise<any> {
  const lang = languageOf(text);
  if (!lang) return { error: "not_an_item" };
  await load(lang);
  const lg = await leagues(league);
  if (!lg.selected) return { error: "leagues", detail: lg.error };
  const parsed = parseClipboard(text);
  if (parsed.isErr()) return { error: parsed.error };
  const choices = uniquesOf(parsed.value);
  // Only one unique has this base: it is that one.
  const item = choices.length === 1 ? { ...parsed.value, info: choices[0] } : parsed.value;
  return open(item, lg.selected, choices);
}

/**
 * The uniques an unidentified unique can be: the game's text names only
 * its base ("Diamond"), which several uniques share (EE2's
 * UnidentifiedResolver; variants of one unique count once, as there).
 */
function uniquesOf(item: ParsedItem): Data.BaseType[] {
  if (item.rarity !== ItemRarity.Unique || !item.isUnidentified || item.info.unique) return [];
  const base = item.info.refName;
  const out: Data.BaseType[] = [];
  const found = Array.from(Data.ITEMS_ITERATOR(JSON.stringify(base)));
  for (let i = 0; i < found.length; i++) {
    const m = found[i];
    if (m.namespace === "UNIQUE" && m.unique && m.unique.base === base && !out.some((u) => u.refName === m.refName)) out.push(m);
  }
  // Uniques newer than the shipped data: the trade site's own list has them.
  const live = tradeUniques[base] || [];
  for (let i = 0; i < live.length; i++) {
    const name = live[i];
    if (out.some((u) => u.refName === name)) continue;
    out.push({ ...item.info, name, refName: name, namespace: "UNIQUE", unique: { base }, icon: "%NOT_FOUND%" } as Data.BaseType);
  }
  return out;
}

/** Whether the item is an unidentified unique that still has to be chosen. */
function unchosen(c: Checked) {
  return c.choices.length > 1 && !c.item.info.unique;
}

/**
 * Says which unique an unidentified one is (one of the view's `choices`)
 * and makes its filters anew. Resolves to the view.
 */
export function identify(refName: string): any {
  const c = current;
  if (!c) return null;
  const info = c.choices.find((u) => u.refName === refName);
  if (!info) return view();
  c.run++;
  return open({ ...c.item, info }, c.league, c.choices);
}

function open(item: ParsedItem, league: string, choices: Data.BaseType[]): any {
  const presets = createPresets(item, {
    league,
    currency: prefs.currency || undefined,
    listingType: prefs.listingType || undefined,
    collapseListings: prefs.collapseListings,
    activateStockFilter: false,
    searchStatRange: prefs.searchStatRange,
    useEn: true,
    defaultAllSelected: prefs.defaultAllSelected,
  });
  // EE2's own "not" lines (a crossbow is no Trarthan Cannon) are no lines of
  // the item: kept out of the window and the estimate, put into each request.
  for (let i = 0; i < presets.presets.length; i++) {
    const pr = presets.presets[i];
    nots.set(pr, pr.stats.filter((s) => s.not));
    pr.stats = pr.stats.filter((s) => !s.not);
    // The trade site counts every socket of an item. EE2 presets the ones
    // still free for another augment (a socket-bound rune like Astrid's
    // Creativity is taken off): MN's staff of three sockets read "2".
    const so = (pr.filters as any).augmentSockets;
    if (so && item.augmentSockets && item.augmentSockets.current > 0) so.value = item.augmentSockets.current;
  }
  current = { item, presets, run: 0, league, choices, anyMin: 1 };
  // MN, 2026-12-24, bought a Sanctified amulet that could not be instilled:
  // the search leaves them out unless the checked item is one itself.
  current.noSanct = !item.isSanctified;
  // MN, 2026-12-27: a listed staff's dead mod was fractured; such items are
  // left out unless the checked one is fractured itself.
  current.noFract = !(item as any).isFractured;
  // poe.ninja's prices, asked in the background (the search waits for them).
  if (prefs.ninja) Ninja.load(league);
  const f = preset(current).filters;
  if (api(current) === "bulk") f.trade.listingType = "online";
  if (prefs.fillMax) {
    for (const st of preset(current).stats) {
      if (st.roll && typeof st.roll.min === "number") {
        const v = st.roll.value;
        const d = Math.abs(v) * prefs.searchStatRange / 100;
        st.roll.max = st.roll.dp ? Math.round((v + d) * 100) / 100 : Math.ceil(v + d);
      }
    }
  }
  return view();
}

function api(c: Checked) {
  const p = preset(c);
  return apiToSatisfySearch(c.item, p.stats, p.filters);
}

/** Whether EE2 would search at once (uniques, unidentified and the like). */
function searchesAtOnce(item: ParsedItem) {
  if (!prefs.smartInitialSearch) return false;
  return Boolean(
    item.rarity === ItemRarity.Unique ||
      item.category === ItemCategory.Charm ||
      !CATEGORY_TO_TRADE_ID.has(item.category!) ||
      item.isUnidentified ||
      item.isVeiled,
  );
}

const NUMERIC: Array<[keyof ItemFilters, string]> = [
  ["itemLevel", "Item level"],
  ["quality", "Quality"],
  ["gemLevel", "Gem level"],
  ["mapTier", "Tier"],
  ["areaLevel", "Area level"],
  ["socketNumber", "Sockets"],
  ["augmentSockets", "Rune sockets"],
  ["stackSize", "Stack"],
  ["awardedAscendancyPoints", "Ascendancy points"],
];

const RARITY: Record<string, string> = { nonunique: "Not unique", normal: "Normal", magic: "Magic", rare: "Rare", unique: "Unique", uniquefoil: "Foil unique" };

/** What QML shows: the item, its filters and whether it searches at once. */
export function view(): any {
  const c = current;
  if (!c) return null;
  const p = preset(c);
  const f = p.filters;
  const it = c.item;
  const filters = [] as any[];
  // The augment sockets can always be asked for on gear that has them
  // (MN, 2026-12-27): they have their own row (`sockets` below).
  if (socketsOk(c) && !f.augmentSockets) (f as any).augmentSockets = { value: 1, disabled: true };
  for (const [key, label] of NUMERIC) {
    const v = f[key] as any;
    if (key === "augmentSockets" && socketsOk(c)) continue;
    if (v && typeof v.value === "number") filters.push({ key, label, value: v.value, max: v.max === undefined ? null : v.max, disabled: !!v.disabled });
  }
  if (f.corrupted && !c.blank) filters.push({ key: "corrupted", label: f.corrupted.value ? "Corrupted" : "Not corrupted", value: null, max: null, disabled: false, fixed: true });
  if (f.unidentified) filters.push({ key: "unidentified", label: "Unidentified", value: null, max: null, disabled: !!f.unidentified.disabled });
  // The rarity can be chosen for all but uniques (`cycle`: a click takes the next).
  if (sanctOk(c)) filters.push({ key: "sanctified", label: "Not sanctified", value: null, max: null, disabled: !c.noSanct });
  if (sanctOk(c)) filters.push({ key: "fractured", label: "Not fractured", value: null, max: null, disabled: !c.noFract });
  if (f.rarity && f.rarity.value) filters.push({ key: "rarity", label: RARITY[f.rarity.value] || f.rarity.value, value: null, max: null, disabled: false, fixed: true, cycle: RARITIES.indexOf(f.rarity.value) >= 0 });
  return {
    name: it.info.name,
    refName: it.info.refName,
    // The base's English name (the crafting data's key for the mods it can have).
    base: it.info.unique ? it.info.unique.base : it.info.namespace === "ITEM" ? it.info.refName : "",
    // The game's picture of it (kept on disk by the app once fetched).
    icon: pictureOf(it.info.icon),
    baseType: it.info.namespace === "UNIQUE" ? (it.info.unique ? it.info.unique.base : "") : "",
    rarity: it.rarity || "",
    category: it.category || "",
    itemLevel: it.itemLevel || 0,
    corrupted: !!it.isCorrupted,
    // Sanctified: can no longer be instilled, and most crafting cannot touch it.
    sanctified: !!it.isSanctified,
    // The search from nothing: its own switches for corruption and the base.
    blank: !!c.blank,
    corrupt: c.blank ? c.corrupt || "no" : "",
    exact: c.blank ? c.exact !== false : false,
    unidentified: !!it.isUnidentified,
    searchName: f.searchExact ? (f.searchExact.name || f.searchExact.baseType || "") : "",
    presets: c.presets.presets.map((x) => ({ id: x.id, active: x.id === c.presets.active })),
    api: api(c),
    league: p.filters.trade.league,
    atOnce: searchesAtOnce(it) && !unchosen(c) && !c.blank,
    // An unidentified unique's possible names (several uniques share a
    // base); `chosen` is the one picked, "" while none is.
    choices: c.choices.length > 1 ? c.choices.map((u) => ({ refName: u.refName, name: u.name, icon: pictureOf(u.icon) })) : [],
    chosen: c.choices.length > 1 && it.info.unique ? it.info.refName : "",
    ninja: prefs.ninja ? Ninja.priceOf(Ninja.known(p.filters.trade.league), it.info.refName) : null,
    filters,
    sockets: socketView(c),
    baseValues: valueView(c),
    stats: p.stats.map((s: StatFilter, i: number) => ({
      index: i,
      set: setNo(s),
      text: s.text,
      tag: s.tag,
      hidden: s.hidden ? hiddenWhy(s.hidden) : "",
      disabled: !!s.disabled,
      value: s.roll ? s.roll.value : null,
      min: s.roll && typeof s.roll.min === "number" ? s.roll.min : null,
      max: s.roll && typeof s.roll.max === "number" ? s.roll.max : null,
      option: s.option ? s.option.value : null,
      dp: !!(s.roll && s.roll.dp),
      // The trade site's stat number: the window finds the mod's tags by it.
      hash: Number((/stat_(\d+)/.exec(String((s.tradeId || [])[0] || "")) || [])[1] || 0),
      ...placeOf(s),
      ...wantedOf(s),
    })),
    // The "at least N of these" group: N and how many mods are in it.
    anyMin: setMin(c, 1),
    // The choice groups in use: { n, min, count }.
    sets: [1, 2, 3].map((n) => ({ n, min: setMin(c, n), count: anyStats(c, n).length })).filter((x) => x.count > 0),
    anyCount: anyStats(c).length,
    // A unique's rolls in their ranges, a weapon's damage per second, and
    // the ticked lines' minimums 15% lower ("nobody sells one like this").
    rolls: rollsOf(c),
    weapon: weaponOf(it),
    lower: lowerOf(c),
    // Gear a build can wear (the planner compares it with what is worn).
    wearable: !c.blank && !it.isUnidentified && WEARABLE.indexOf(String(it.category)) >= 0,
    // The level its wearer needs (0 when the text names none).
    needs: it.requires && it.requires.level ? it.requires.level : 0,
    listingType: f.trade.listingType,
    currency: f.trade.currency || "",
    advanced: hasModInfo(it),
    mods: hasModInfo(it) ? modsOf(it, p.stats) : [],
  };
}

/**
 * How good a unique's rolls are: each rolled line's place in its range in
 * percent, and their average. The ranges come with the advanced copy
 * (Alt held); null without them.
 */
function rollsOf(c: Checked): { pct: number; lines: Array<{ index: number; text: string; value: number; low: number; high: number; pct: number }> } | null {
  if (c.item.rarity !== ItemRarity.Unique || c.item.isUnidentified) return null;
  const lines: any[] = [];
  let sum = 0;
  preset(c).stats.forEach((s, index) => {
    const r = s.roll;
    const tag = s.tag as string;
    if (!r || !r.bounds || typeof r.goodness !== "number" || tag === "property" || tag === "pseudo") return;
    const pct = Math.max(0, Math.min(1, r.goodness));
    sum += pct;
    lines.push({ index, text: s.text, value: r.value, low: r.bounds.min, high: r.bounds.max, pct: Math.round(pct * 100) });
  });
  return lines.length ? { pct: Math.round((sum / lines.length) * 100), lines } : null;
}

/** A weapon's damage per second as it is, and at 20% quality; null for the rest. */
function weaponOf(it: ParsedItem): any {
  const speed = it.weaponAS || 0;
  if (!speed || (!it.weaponPHYSICAL && !it.weaponELEMENTAL && !it.weaponCHAOS)) return null;
  const phys = (it.weaponPHYSICAL || 0) * speed;
  const phys20 = it.weaponPHYSICAL ? propAt20Quality(it.weaponPHYSICAL, QUALITY_STATS.PHYSICAL_DAMAGE, it).roll.value * speed : 0;
  const ele = (it.weaponELEMENTAL || 0) * speed;
  const chaos = (it.weaponCHAOS || 0) * speed;
  return { total: phys + ele + chaos, total20: phys20 + ele + chaos, physical: phys, physical20: phys20, elemental: ele, chaos };
}

const WEARABLE = [
  "Helmet", "Body Armour", "Gloves", "Boots", "Shield", "Amulet", "Belt", "Ring", "Jewel", "Quiver", "Claw", "Bow", "Sceptre", "Wand",
  "Staff", "Warstaff", "Dagger", "One Hand Axe", "Two Hand Axe", "One Hand Mace", "Two Hand Mace", "One Hand Sword", "Two Hand Sword",
  "Crossbow", "Focus", "Spear", "Flail", "Buckler", "Talisman", "TrapTool", "Targe", "CrestShield",
];

const LOWER = 0.85;

/**
 * Whether the search can leave Sanctified items out: gear, or a search
 * from nothing (only a Rare can be Sanctified, by a Divine Orb under an
 * Omen of Sanctification).
 */
function sanctOk(c: Checked) {
  if (c.blank) return true;
  return api(c) !== "bulk" && c.item.rarity !== "Unique" && WEARABLE.indexOf(String(c.item.category)) >= 0;
}

// Gear without augment sockets.
const NO_SOCKETS = ["Amulet", "Belt", "Ring", "Jewel", "Quiver", "TrapTool"];
function socketsOk(c: Checked) {
  return api(c) !== "bulk" && WEARABLE.indexOf(String(c.item.category)) >= 0 && NO_SOCKETS.indexOf(String(c.item.category)) < 0;
}
// How many augment sockets a kind of gear can have at most: a body armour
// up to six on some uniques, a two-handed weapon two and by corruption
// three, the rest one and by corruption two (MN, 2026-12-27). The fields
// take any number up to six.
const TWO_HANDED = ["Bow", "Staff", "Warstaff", "Two Hand Axe", "Two Hand Mace", "Two Hand Sword", "Crossbow", "Talisman"];
function mostSockets(c: Checked) {
  const cat = String(c.item.category);
  return cat === "Body Armour" ? 6 : TWO_HANDED.indexOf(cat) >= 0 ? 3 : 2;
}
const socketMax = new WeakMap<object, number>();
function socketView(c: Checked) {
  const v = preset(c).filters.augmentSockets as any;
  if (!socketsOk(c) || !v) return null;
  const max = socketMax.get(c);
  return { min: v.disabled ? null : v.value, max: max === undefined ? null : max, most: mostSockets(c) };
}
/**
 * The augment sockets asked for: at least `min` and at most `max` of the
 * whole number on the item (null for no bound; "keep" leaves it).
 */
export function setSockets(min: number | null | "keep", max: number | null | "keep") {
  if (!current || !socketsOk(current)) return view();
  const v = preset(current).filters.augmentSockets as any;
  if (!v) return view();
  const n = function (x: any) { return Math.max(0, Math.min(6, Math.floor(Number(x) || 0))); };
  if (min === null) { v.disabled = true; v.value = 1; }
  else if (min !== "keep" && min !== undefined) { v.disabled = false; v.value = n(min); }
  if (max === null) socketMax.delete(current);
  else if (max !== "keep" && max !== undefined) socketMax.set(current, n(max));
  // A lowest count above the highest finds nothing: the one just set wins.
  const top = socketMax.get(current);
  if (top !== undefined && !v.disabled && v.value > top) {
    if (max !== "keep" && max !== null && max !== undefined) v.value = top; else socketMax.set(current, v.value);
  }
  return view();
}
// The base values a search from nothing can ask for (MN, 2026-12-28: "wie
// viel Armour, ES oder andere Basiswerte das Item haben soll"), by the
// trade site's keys under equipment_filters.
const DEFENCES: Array<[string, string]> = [["ar", "Armour"], ["ev", "Evasion"], ["es", "Energy Shield"]];
const DAMAGE: Array<[string, string]> = [["dps", "Total DPS"], ["pdps", "Physical DPS"], ["edps", "Elemental DPS"]];
const DEFENDED = ["Helmet", "Body Armour", "Gloves", "Boots", "Shield", "Buckler", "Targe", "CrestShield", "Focus"];
const NO_DAMAGE = ["Amulet", "Belt", "Ring", "Jewel", "Quiver", "TrapTool", "Sceptre"];
function valueFields(c: Checked): Array<[string, string]> {
  const cat = String(c.item.category);
  if (!c.blank || WEARABLE.indexOf(cat) < 0) return [];
  if (DEFENDED.indexOf(cat) >= 0) return cat === "Focus" ? [DEFENCES[2]] : DEFENCES;
  return NO_DAMAGE.indexOf(cat) >= 0 ? [] : DAMAGE;
}
function valueView(c: Checked) {
  const v = c.values || {};
  return valueFields(c).map(function (f) { return { key: f[0], label: f[1], min: v[f[0]] ? v[f[0]].min : null, max: v[f[0]] ? v[f[0]].max : null }; });
}
/** A base value asked for: `min`/`max` numbers, null for none, "keep" as it is. */
export function setBaseValue(key: string, min: number | null | "keep", max: number | null | "keep") {
  if (!current || !valueFields(current).some(function (f) { return f[0] === key; })) return view();
  const all = current.values || (current.values = {});
  const v = all[key] || (all[key] = { min: null, max: null });
  const n = function (x: any) { return typeof x === "number" && isFinite(x) && x >= 0 ? Math.floor(x) : null; };
  if (min !== "keep" && min !== undefined) v.min = n(min);
  if (max !== "keep" && max !== undefined) v.max = n(max);
  return view();
}
function valueFilter(c: Checked, req: any) {
  const q = req && req.query;
  const fields = valueFields(c);
  if (!q || !c.values) return;
  for (let i = 0; i < fields.length; i++) {
    const v = c.values[fields[i][0]];
    if (!v || (v.min === null && v.max === null)) continue;
    if (!q.filters) q.filters = {};
    const eq = q.filters.equipment_filters || (q.filters.equipment_filters = { filters: {} });
    if (!eq.filters) eq.filters = {};
    const r: any = {};
    if (v.min !== null) r.min = v.min;
    if (v.max !== null) r.max = v.max;
    eq.filters[fields[i][0]] = r;
  }
}
/** The highest count of augment sockets, put into the trade request. */
function socketFilter(c: Checked, req: any) {
  const top = socketMax.get(c);
  const q = req && req.query;
  if (top === undefined || !q || !socketsOk(c)) return;
  if (!q.filters) q.filters = {};
  const eq = q.filters.equipment_filters || (q.filters.equipment_filters = { filters: {} });
  if (!eq.filters) eq.filters = {};
  const r = eq.filters.rune_sockets || (eq.filters.rune_sockets = {});
  r.max = top;
}
/** The trade site's own filter for fractured items, set or taken away. */
function fractFilter(c: Checked, req: any) {
  const q = req && req.query;
  if (!q || !sanctOk(c)) return;
  if (!q.filters) q.filters = {};
  const misc = q.filters.misc_filters || (q.filters.misc_filters = { filters: {} });
  if (!misc.filters) misc.filters = {};
  if (c.noFract) misc.filters.fractured_item = { option: "false" };
  else delete misc.filters.fractured_item;
  if (!Object.keys(misc.filters).length) delete q.filters.misc_filters;
}

/** The trade site's own filter for Sanctified items, set or taken away. */
function sanctFilter(c: Checked, req: any) {
  const q = req && req.query;
  if (!q || !sanctOk(c)) return;
  if (!q.filters) q.filters = {};
  const misc = q.filters.misc_filters || (q.filters.misc_filters = { filters: {} });
  if (!misc.filters) misc.filters = {};
  if (c.noSanct) misc.filters.sanctified = { option: "false" };
  else delete misc.filters.sanctified;
  if (!Object.keys(misc.filters).length) delete q.filters.misc_filters;
}

/** The ticked lines whose bound 15% lower differs: what "Search 15% lower" would ask. */
function lowerOf(c: Checked): Array<{ index: number; text: string; from: number; to: number }> {
  const out: any[] = [];
  preset(c).stats.forEach((s, index) => {
    // Skill levels, Spirit and movement speed set the price: they stay.
    if (s.disabled || !s.roll || Value.isKeyLine(s.statRef)) return;
    const upper = typeof s.roll.min !== "number";
    const from = upper ? s.roll.max : s.roll.min;
    if (typeof from !== "number") return;
    const to = Value.lowered(from, LOWER, s.roll.dp, upper);
    if (to !== from) out.push({ index, text: s.text, from, to });
  });
  return out;
}

/** Lowers every ticked line's bound by 15% (MN, 2026-12-23). */
export function lowerAll() {
  if (!current) return view();
  const list = lowerOf(current);
  const stats = preset(current).stats;
  for (let i = 0; i < list.length; i++) {
    const roll = stats[list[i].index].roll!;
    if (typeof roll.min === "number") roll.min = list[i].to;
    else roll.max = list[i].to;
  }
  return view();
}

// The item's mods as the game's advanced copy lists them (MN: "what is on
// the item, what comes from prefixes, what from suffixes"): each with its
// own lines (the rolled values with the tier's range in brackets, as the
// game writes them), its tier, and the stat line that searches for it, or
// where EE2 counted it instead (a total, the item's values).
interface ModRow {
  group: string;
  name: string;
  tier: number | null;
  lines: { text: string; parts: Array<{ t: string; range: boolean }> }[];
  filter: number | null;
  folded: string;
  /** The mod's tags as the advanced copy names them ("Life", "Defences"). */
  tags: string[];
  /** Other stat lines that search for a further line of this mod. */
  more: number[];
  /** Said beside the line ("24 before the 35% quality"). */
  note: string;
  /** Counted in a total or the values, and searchable as its own line too (`searchExact`). */
  exact: boolean;
}
// The mods behind the rows of the last view, for `searchExact`.
let rowMods: any[] = [];
function exactId(mod: any, ps: any): string {
  const ids = ps && ps.stat && ps.stat.trade ? ps.stat.trade.ids : null;
  if (!ids) return "";
  const own = ids[String(mod.info.type)] || ids.explicit;
  return own && own.length ? String(own[0]) : "";
}
/**
 * A mod EE2 only counts in a total or in the item's values becomes a
 * line of its own (MN, 2026-12-30: every mod on the item must be
 * searchable as it stands, nothing barred): its stats are added as lines
 * with the item's values as the least.
 */
export function searchExact(row: number) {
  if (!current) return view();
  const mod = rowMods[row];
  if (!mod) return view();
  const stats = preset(current).stats;
  for (let k = 0; k < mod.stats.length; k++) {
    const ps = mod.stats[k];
    const id = exactId(mod, ps);
    if (!id || stats.some((x) => x.tradeId[0] === id && (x.sources || []).some((y) => y.modifier === mod))) continue;
    const incr = mod.info.rollIncr ? Number(mod.info.rollIncr) : 0;
    const raw = ps.roll ? ps.roll.value : 0;
    const up = (x: number) => ps.roll && incr > 0 && !ps.roll.unscalable ? Math.trunc((x + (x * incr) / 100 + Number.EPSILON) * (ps.roll.dp ? 100 : 1)) / (ps.roll.dp ? 100 : 1) : x;
    const value = up(raw);
    const filter: StatFilter = {
      tradeId: [id],
      statRef: ps.stat.ref,
      text: ps.stat.ref,
      tag: String(mod.info.type) as any,
      sources: [{ modifier: mod, stat: ps, contributes: ps.roll ? { value, min: up(ps.roll.min), max: up(ps.roll.max) } : undefined }] as any,
      disabled: false,
    };
    // The least asked for: the tier's lowest roll, as EE2 sets it for the other lines.
    const least = ps.roll && typeof ps.roll.min === "number" && up(ps.roll.min) <= value ? up(ps.roll.min) : value;
    if (ps.roll) filter.roll = { value, min: least, max: "", default: { min: least, max: value }, dp: !!ps.roll.dp, isNegated: false, tradeInvert: !!(ps.stat.trade && ps.stat.trade.inverted) };
    stats.push(filter);
  }
  return view();
}
function modsOf(item: ParsedItem, stats: StatFilter[]): ModRow[] {
  const out: ModRow[] = [];
  const used = new Set<object>();
  const sections = item.rawText.split(/\r?\n--------\r?\n/);
  const filterOf = (mod: object | null, text: string) => {
    let filter: number | null = null;
    let folded = "";
    stats.forEach((st, i) => {
      if (filter !== null) return;
      const own = (st.sources || []).some((x) => x.modifier === mod);
      const tag = st.tag as string;
      if (tag === "property" || tag === "pseudo") {
        if (own && !folded) folded = tag === "pseudo" ? "totals" : "values";
        return;
      }
      if (own || (!mod && sameLine(st.text, text))) filter = i;
    });
    return { filter, folded: filter === null ? folded : "" };
  };
  for (const section of sections) {
    const rows = section.split(/\r?\n/).filter((l) => l.length > 0);
    if (!rows.some((l) => /^\{.*\}$/.test(l))) {
      // A section of fixed lines without headers (runes, enchants).
      for (const l of rows) {
        const m = l.match(/^(.*\S) \(([^()]+)\)$/);
        if (!m || !/^(rune|added rune|enchant|implicit|Rune|Verzauberung|implizit)$/i.test(m[2])) continue;
        const text = m[1];
        out.push({ group: "fixed", name: "", tier: null, lines: [line(text)], tags: [], more: [], note: "", exact: false, ...filterOf(null, text) });
      }
      continue;
    }
    let row: ModRow | null = null;
    for (const l of rows) {
      if (/^\{.*\}$/.test(l)) {
        const name = (l.match(/"([^"]+)"/) || [])[1] || "";
        const num = l.match(/\((?:[^():]+):\s*(\d+)\)/);
        const tier = num ? Number(num[1]) : null;
        const mod = item.newMods.find((m) => !used.has(m) && (m.info.name || "") === name && (name || m.info.tier === undefined || m.info.tier === tier) && (name !== "" || (m.info.type as string) !== "explicit"))
          || item.newMods.find((m) => !used.has(m) && (m.info.name || "") === name);
        if (mod) used.add(mod);
        const type = mod ? (mod.info.type as string) : "";
        const gen = mod ? mod.info.generation : undefined;
        const group = gen === "prefix" || gen === "suffix" ? gen : type === "explicit" || type === "" ? "lines" : "fixed";
        const tierNo = mod && typeof mod.info.tier === "number" ? mod.info.tier : tier;
        row = { group, name, tier: tierNo, lines: [], filter: null, folded: "", tags: mod && mod.info.tags ? mod.info.tags.slice() : [], more: [], note: "", exact: false, mod } as any;
        out.push(row!);
        continue;
      }
      if (!row) continue;
      row.lines.push(line(l.replace(/ \u2014 Unscalable Value$/, "").replace(/ \((implicit|enchant|rune|added rune|crafted|fractured|desecrated|implizit)\)$/i, "")));
    }
  }
  for (const r of out as any[]) {
    if (r.mod === undefined) continue;
    const f = r.mod ? filterOf(r.mod, "") : filterOf(null, r.lines.length ? r.lines[0].text : "");
    r.filter = f.filter;
    r.folded = f.folded;
    // A mod of two lines: the stat lines that search for its other lines
    // (the staff's "extra Cold Damage" and "Cast Speed" of one alloy mod).
    if (r.mod && r.lines.length > 1) stats.forEach((st, i) => {
      const tag = st.tag as string;
      if (i !== r.filter && tag !== "property" && tag !== "pseudo" && (st.sources || []).some((x) => x.modifier === r.mod)) r.more.push(i);
    });
    // The copy writes the roll before a catalyst's quality, the game's
    // tooltip and the search the value with it (MN, 2026-12-30: "+3" read
    // where the item has +4): the line shows what the item has, the roll
    // is said beside it.
    const st = r.filter !== null ? stats[r.filter] : null;
    const incr = r.mod && (r.mod.info as any).rollIncr ? Number((r.mod.info as any).rollIncr) : 0;
    if (st && st.roll && r.lines.length === 1 && incr > 0) {
      const first = r.lines[0].parts[0];
      const nums = r.lines[0].text.match(/\d+(?:\.\d+)?/g) || [];
      const m = first && !first.range ? first.t.match(/^(\D*)(\d+(?:\.\d+)?)/) : null;
      if (nums.length === 1 && m && Number(m[2]) !== st.roll.value && st.roll.value > Number(m[2])) {
        first.t = m[1] + String(st.roll.value) + first.t.slice(m[0].length);
        r.lines[0].text = r.lines[0].text.replace(m[2], String(st.roll.value));
        r.note = m[2] + " before the " + incr + "% quality";
      }
    }
    r.exact = !!r.mod && r.filter === null && r.folded !== "" && r.mod.stats.some((ps: any) => exactId(r.mod, ps) !== "");
  }
  const shown = (out as any[]).filter((r) => r.lines.length > 0);
  rowMods = shown.map((r) => r.mod || null);
  shown.forEach((r, i) => { r.at = i; });
  for (const r of shown) delete r.mod;
  return shown;
}
// A line split into the rolled text and the tier's ranges: "+33(31-35)%"
// becomes "+33", range "31–35", "%".
function line(text: string) {
  const parts: Array<{ t: string; range: boolean }> = [];
  const re = /(\d)\((-?[\d.]+)-(-?[\d.]+)\)/g;
  let last = 0;
  let m: RegExpExecArray | null;
  while ((m = re.exec(text))) {
    parts.push({ t: text.slice(last, m.index + 1), range: false });
    parts.push({ t: m[2] + "\u2013" + m[3], range: true });
    last = m.index + m[0].length;
  }
  parts.push({ t: text.slice(last), range: false });
  return { text: parts.filter((x) => !x.range).map((x) => x.t).join(""), parts };
}
function sameLine(template: string, text: string) {
  const esc = template.replace(/[.*+?^${}()|[\]\\]/g, "\\$&").replace(/#/g, "[+-]?[\\d.]+");
  return new RegExp("^\\+?" + esc + "$").test(text);
}

// Where a line stands on the item, as the game's tooltip orders it: fixed
// lines (implicit, enchant, runes), prefixes, suffixes, EE2's totals. The
// prefix/suffix split, the tier and its range come only with the game's
// advanced copy (Ctrl+C with Alt held); without it explicit lines are "lines".
/** A wanted mod's own place in the window: its group and side. */
function wantedOf(s: StatFilter): { added: boolean; any?: boolean; side?: string; note?: string; group?: string } {
  const a = added.get(s);
  if (!a) return { added: false };
  return { added: true, any: setNo(s) > 0, side: a.side, note: a.note, group: setNo(s) > 0 ? "anyof" : "wanted" };
}

function placeOf(s: StatFilter): { group: string; tier: number | null; low: number | null; high: number | null } {
  const src = s.sources && s.sources.length ? s.sources : [];
  const types = src.map((x) => x.modifier.info.type as string);
  const tag = s.tag as string;
  let group = "lines";
  if (tag === "property") group = "properties";
  else if (tag === "pseudo") group = "totals";
  else if (types.some((t) => t === "implicit" || t === "enchant" || t === "rune" || t === "added-rune" || t === "skill") || tag === "implicit" || tag === "enchant" || tag === "rune" || tag === "added-rune") group = "fixed";
  else {
    const gen = src.map((x) => x.modifier.info.generation).find((g) => g === "prefix" || g === "suffix");
    if (gen) group = gen;
    else if (tag === "fractured" || tag === "desecrated" || tag === "crafted") group = "lines";
  }
  let tier: number | null = null;
  let low: number | null = null;
  let high: number | null = null;
  if (src.length === 1 && group !== "totals" && group !== "properties") {
    const one = src[0];
    if (typeof one.modifier.info.tier === "number") tier = one.modifier.info.tier;
    const c = one.contributes;
    if (c && typeof c.min === "number" && typeof c.max === "number" && (c.min !== c.max || tier !== null)) {
      low = c.min;
      high = c.max;
    }
  }
  return { group, tier, low, high };
}

function hasModInfo(item: ParsedItem) {
  return item.newMods.some((m) => typeof m.info.tier === "number" || m.info.generation === "prefix" || m.info.generation === "suffix");
}

/** Sets a trade choice of the checked item: listingType or currency. */
export function setTrade(key: "listingType" | "currency", value: string) {
  if (!current) return view();
  const t = preset(current).filters.trade as any;
  t[key] = value || undefined;
  if (key === "listingType" && !value) t.listingType = "any";
  return view();
}

// EE2's reasons for leaving a line out of the search at first, in its words.
function hiddenWhy(key: string) {
  const text = useI18n().t(key);
  return text && text !== key ? text : "left out at first";
}

/**
 * Switches a stat line on or off; `min`/`max` (numbers, or null for none)
 * narrow it. "keep" (or leaving it out) keeps that bound as it is: QML's
 * `undefined` arrives here as null through JSON, which cleared the other
 * bound (MN, 0.8.55).
 */
export function setStat(index: number, disabled: boolean, min?: number | null | "keep", max?: number | null | "keep") {
  if (!current) return view();
  const s = preset(current).stats[index];
  if (!s) return view();
  s.disabled = disabled;
  if (s.roll && min !== undefined && min !== "keep") s.roll.min = min === null ? "" : min;
  if (s.roll && max !== undefined && max !== "keep") s.roll.max = max === null ? "" : max;
  return view();
}

// A wanted mod the person added from the list of mods the base can have
// (MN, 2026-12-20: change the mods of a scanned item and search, or give
// a choice of mods and search for "some of these").
interface Added { any: boolean; side: string; note: string }
const added = new WeakMap<object, Added>();

/** The trade site's stat with this number: EE2's own entry for it, if it has one. */
function knownStat(id: string): any {
  const found = Array.from(Data.STATS_ITERATOR(JSON.stringify(id)));
  for (let i = 0; i < found.length; i++) {
    const ids = (found[i] as any).trade && (found[i] as any).trade.ids;
    if (!ids) continue;
    const kinds = Object.keys(ids);
    for (let k = 0; k < kinds.length; k++) if (ids[kinds[k]].indexOf(id) >= 0) return found[i];
  }
  return null;
}

/**
 * Adds a wanted mod to the search: `hash` is the trade site's stat number
 * (Path of Building's tradeHashes), `text` its line with # for the value,
 * `min`/`max` the wanted values (null for none), `any` puts it into the
 * "at least N of these" group instead of the must-haves, `side` "prefix" or
 * "suffix", `kind` the trade site's kind of mod ("explicit", "desecrated", or
 * "enchant" for the implicit a Vaal Orb gives).
 */
export function addStat(spec: { hash: number; text: string; min: number | null; max: number | null; any: boolean; side: string; kind?: string; note?: string }) {
  if (!current || !spec || !(spec.hash > 0)) return view();
  const stats = preset(current).stats;
  const id = (spec.kind || "explicit") + ".stat_" + Math.floor(spec.hash);
  for (let i = 0; i < stats.length; i++) if (added.has(stats[i]) && stats[i].tradeId[0] === id) return view();
  const known = knownStat(id);
  const has = typeof spec.min === "number" || typeof spec.max === "number";
  const value = typeof spec.min === "number" ? spec.min : typeof spec.max === "number" ? spec.max : 0;
  const filter: StatFilter = {
    tradeId: [id],
    statRef: known ? known.ref : spec.text,
    text: spec.text,
    tag: (spec.kind === "desecrated" ? "desecrated" : spec.kind === "enchant" ? "enchant" : "explicit") as any,
    sources: [],
    disabled: false,
  };
  // A line without a number ("Cannot be Frozen") has no roll.
  if (has || spec.text.indexOf("#") >= 0) {
    filter.roll = {
      value,
      min: typeof spec.min === "number" ? spec.min : "",
      max: typeof spec.max === "number" ? spec.max : "",
      default: { min: value, max: value },
      dp: !!(known && known.dp) || value % 1 !== 0,
      isNegated: false,
      tradeInvert: !!(known && known.trade && known.trade.inverted),
    };
  }
  if (spec.any) setOf.set(filter, 1);
  added.set(filter, { any: false, side: spec.side === "suffix" ? "suffix" : "prefix", note: spec.note || "" });
  stats.push(filter);
  return view();
}

/** Takes a wanted mod (one `addStat` added) out again. */
export function removeStat(index: number) {
  if (!current) return view();
  const stats = preset(current).stats;
  if (stats[index] && added.has(stats[index])) stats.splice(index, 1);
  return view();
}

/** Moves a wanted mod between the must-haves and the "at least N of these" group. */
export function setAny(index: number, any: boolean) {
  if (!current) return view();
  return setGroup(index, any ? 1 : 0);
}

/** How many of the "at least N of these" mods an item must have. */
export function setAnyMin(n: number) {
  if (current) current.anyMin = Math.max(1, Math.floor(n) || 1);
  return view();
}

// The choice groups (MN, 2026-12-30: "1 oder 2 von drei Mods", several
// such groups, with the item's own mods too): any stat line can be put
// into group 1, 2 or 3 (A, B, C in the window); each group asks for at
// least N of its lines, as the trade site's "Count" group does.
const setOf = new WeakMap<object, number>();
const SETS = 3;
function setNo(s: StatFilter): number {
  const n = setOf.get(s);
  if (n) return n;
  const a = added.get(s);
  return a && a.any ? 1 : 0;
}
function anyStats(c: Checked, n?: number): StatFilter[] {
  return preset(c).stats.filter((s) => setNo(s) === (n || 1) && !s.disabled);
}
function setMin(c: Checked, n: number): number {
  const want = n === 1 ? c.anyMin : (c.setMins && c.setMins[n]) || 1;
  return Math.min(want, Math.max(1, anyStats(c, n).length));
}
/** Puts a stat line into choice group `n` (1 to 3), or back to the must-haves (0). */
export function setGroup(index: number, n: number) {
  if (!current) return view();
  const s = preset(current).stats[index];
  if (!s) return view();
  const to = Math.max(0, Math.min(SETS, Math.floor(n) || 0));
  const a = added.get(s);
  if (a) a.any = false;
  if (to) { setOf.set(s, to); s.disabled = false; } else setOf.delete(s);
  return view();
}
/** How many of choice group `n`'s lines an item must have. */
export function setGroupMin(n: number, min: number) {
  if (!current) return view();
  const v = Math.max(1, Math.floor(min) || 1);
  if (n === 1) current.anyMin = v;
  else { if (!current.setMins) current.setMins = {}; current.setMins[n] = v; }
  return view();
}

/**
 * A search from nothing: the corruption asked for (EE2 only knows the
 * copied item's own) and, where any base of the kind will do, no base name.
 */
function blankFilters(c: Checked, req: any) {
  const q = req && req.query;
  if (!q) return;
  if (!q.filters) q.filters = {};
  const misc = q.filters.misc_filters || (q.filters.misc_filters = { filters: {} });
  if (!misc.filters) misc.filters = {};
  const mode = c.corrupt || "no";
  delete misc.filters.corrupted;
  delete misc.filters.twice_corrupted;
  if (mode === "no") misc.filters.corrupted = { option: "false" };
  else if (mode === "yes") misc.filters.corrupted = { option: "true" };
  else if (mode === "twice") misc.filters.twice_corrupted = { option: "true" };
  if (!Object.keys(misc.filters).length) delete q.filters.misc_filters;
  if (c.exact === false) delete q.type;
  else if (!q.type) q.type = c.item.info.refName;
}

/**
 * The bases the search knows, of those named: name -> its picture's
 * address ("" when the data has none). A base newer than EE2's data is
 * left out.
 */
export async function bases(names: string[]): Promise<Record<string, string>> {
  if (!loaded) await load("en");
  // One pass over the items (a lookup per name took 20 s for 1800 names).
  const wanted: Record<string, boolean> = {};
  for (let i = 0; i < (names || []).length; i++) wanted[String(names[i])] = true;
  const out: Record<string, string> = {};
  const found = Array.from(Data.ITEMS_ITERATOR('"namespace": "ITEM"'));
  for (let k = 0; k < found.length; k++) {
    const m = found[k];
    if (m.namespace === "ITEM" && wanted[m.refName] && out[m.refName] === undefined) out[m.refName] = pictureOf(m.icon);
  }
  return out;
}

// The search from nothing beyond bases (MN, 2026-12-27: "das soll meine
// Suche im Allgemeinen ersetzen, also muss ich alles finden können"): what
// each kind of the item data is listed under, and by which name.
const SECTION_OF: Record<string, [string, string]> = {
  Currency: ["currency", "Orbs and more"], Omen: ["currency", "Omens"], SoulCore: ["runes", "Other augments"],
  UncutSkillGem: ["gem", "Uncut gems"], Incubator: ["currency", "Other"], AssassinCoin: ["currency", "Other"], BrequelFruit: ["currency", "Other"],
  Map: ["maps", "Waystones"], MapFragment: ["maps", "Fragments"], MiscMapItem: ["maps", "Other"], PinnacleKey: ["maps", "Pinnacle keys"],
  VaultKey: ["maps", "Vault keys"], Breachstone: ["maps", "Other"], ExpeditionLogbook: ["maps", "Other"], TowerAugment: ["maps", "Tablets"],
  Charm: ["other", "Charms"], Flask: ["other", "Flasks"], Relic: ["other", "Relics"],
};
// The kinds the game's data does not tell apart, by their names (the
// areas of the search from nothing; MN, 2026-12-27).
function finerKind(cat: string, name: string, kind: string): string {
  if (cat === "Currency") {
    if (name.indexOf("Essence") >= 0) return "Essences";
    if (name.indexOf("Catalyst") >= 0) return "Catalysts";
    if (name.indexOf("Liquid") >= 0) return "Liquid emotions";
    if (/(Jawbone|Rib|Collarbone|Cranium|Vertebrae)$/.test(name)) return "Abyssal bones";
  }
  if (cat === "SoulCore") {
    if (name.indexOf("Soul Core") >= 0) return "Soul cores";
    if (name.indexOf("Rune") >= 0) return "Runes";
    if (name.indexOf("Idol") >= 0) return "Idols";
  }
  return kind;
}
// EE2's names for kinds, as the game calls them.
const KIND_NAME: Record<string, string> = { CrestShield: "Crest Shield", TowerAugment: "Tablet", Warstaff: "Quarterstaff", TrapTool: "Trap", "": "Other" };
const GEM_KIND: Record<string, string> = { "Active Skill Gem": "Skill gems", "Support Skill Gem": "Support gems", MetaSkillGem: "Meta gems" };
// Kinds the game copies as an item with an item level, not as a stack.
const AS_ITEM: Record<string, boolean> = { Map: true, Charm: true, Flask: true, Relic: true, TowerAugment: true, MiscMapItem: true };

/**
 * Everything the search knows that is not a craftable base: uniques (by
 * their base's kind), gems, currency, runes, map items and the rest, each
 * { name, kind, icon, ns, cat, base }, by section.
 */
export async function catalog(): Promise<Record<string, any[]>> {
  if (!loaded) await load("en");
  const out: Record<string, any[]> = { unique: [], gem: [], currency: [], runes: [], maps: [], other: [] };
  const kindOf: Record<string, string> = {};
  const items = Array.from(Data.ITEMS_ITERATOR('"namespace": "ITEM"'));
  for (let k = 0; k < items.length; k++) {
    const m: any = items[k];
    const cat = m.craftable ? String(m.craftable.category || "") : "";
    if (kindOf[m.refName] === undefined) kindOf[m.refName] = cat;
    const to = SECTION_OF[cat];
    if (to) out[to[0]].push({ name: m.refName, kind: finerKind(cat, String(m.refName), to[1]), icon: pictureOf(m.icon), ns: "ITEM", cat, base: "" });
  }
  const seen: Record<string, boolean> = {};
  const uniques = Array.from(Data.ITEMS_ITERATOR('"namespace": "UNIQUE"'));
  for (let k = 0; k < uniques.length; k++) {
    const m: any = uniques[k];
    if (!m.unique || seen[m.refName]) continue;
    seen[m.refName] = true;
    out.unique.push({ name: m.refName, kind: KIND_NAME[kindOf[m.unique.base] || ""] || kindOf[m.unique.base], icon: pictureOf(m.icon), ns: "UNIQUE", cat: "", base: m.unique.base });
  }
  const gems = Array.from(Data.ITEMS_ITERATOR('"namespace": "GEM"'));
  for (let k = 0; k < gems.length; k++) {
    const m: any = gems[k];
    const cat = m.craftable ? String(m.craftable.category || "") : "";
    out.gem.push({ name: m.refName, kind: GEM_KIND[cat] || "Other gems", icon: pictureOf(m.icon), ns: "GEM", cat, base: "" });
  }
  return out;
}

/**
 * Opens one entry of `catalog` in the price check, as if it had been
 * copied in the game: the text the game would copy for it, read by `check`
 * (so a unique or a currency searches at once, as a copied one does).
 */
export async function find(spec: { name: string; ns: string; cat?: string; base?: string }, league: string): Promise<any> {
  const clean = (t: any) => String(t || "").replace(/[\r\n]/g, " ");
  const name = clean(spec.name);
  let text: string;
  if (spec.ns === "UNIQUE") text = "Item Class: Search\nRarity: Unique\n" + name + "\n" + clean(spec.base) + "\n--------\n";
  else if (spec.ns === "GEM") text = "Rarity: Gem\n" + name + "\n--------\nLevel: 1\n";
  else if (AS_ITEM[String(spec.cat)]) text = "Item Class: Search\nRarity: Normal\n" + name + "\n--------\n";
  else text = "Item Class: Search\nRarity: Currency\n" + name + "\n--------\nStack Size: 1/10\n";
  return check(text, league);
}

/**
 * Starts a search from nothing: a Rare of the chosen base with no mods, as
 * if it had been copied in the game. The wanted mods are added to it.
 */
export async function blank(spec: { base: string; itemLevel?: number; sockets?: number; corrupt?: string; exact?: boolean; rarity?: string; values?: Record<string, { min: number | null; max: number | null }> }, league: string): Promise<any> {
  await load("en");
  const lg = await leagues(league);
  if (!lg.selected) return { error: "leagues", detail: lg.error };
  const base = String(spec.base || "").replace(/[\r\n]/g, " ");
  const level = Math.max(0, Math.min(100, Math.floor(Number(spec.itemLevel) || 0)));
  const sockets = Math.max(0, Math.min(6, Math.floor(Number(spec.sockets) || 0)));
  let text = "Item Class: Search\nRarity: Rare\nNew Search\n" + base + "\n--------\n";
  if (sockets > 0) text += "Sockets: " + new Array(sockets + 1).join("S ") + "\n--------\n";
  // The parser wants an item level; 100 lets every tier into the list.
  text += "Item Level: " + (level || 100) + "\n";
  const parsed = parseClipboard(text);
  if (parsed.isErr()) return { error: parsed.error };
  open(parsed.value, lg.selected, []);
  const c = current!;
  c.blank = true;
  c.corrupt = ["no", "any", "yes", "twice"].indexOf(String(spec.corrupt)) >= 0 ? String(spec.corrupt) : "no";
  c.exact = spec.exact !== false;
  if (spec.values) for (const k in spec.values) { const w = spec.values[k]; if (w) setBaseValue(k, w.min === undefined ? null : w.min, w.max === undefined ? null : w.max); }
  const il = preset(c).filters.itemLevel as any;
  if (il && typeof il.value === "number") { il.value = level || il.value; il.disabled = level === 0; }
  // A crafting base: Normal, Magic or Rare only.
  const ra = preset(c).filters.rarity as any;
  if (ra && spec.rarity && RARITIES.indexOf(String(spec.rarity)) >= 0) ra.value = String(spec.rarity);
  const so = preset(c).filters.augmentSockets as any;
  if (so && sockets > 0) so.disabled = false;
  return view();
}

/** A search from nothing: which corruption is asked for. */
export function setCorrupt(mode: string) {
  if (current && current.blank && ["no", "any", "yes", "twice"].indexOf(mode) >= 0) current.corrupt = mode;
  return view();
}

/** A search from nothing: only this base, or any base of its kind. */
export function setExact(on: boolean) {
  if (current && current.blank) current.exact = !!on;
  return view();
}

/**
 * EE2's trade request with the "at least N of these" mods taken out of the
 * must-haves and put into a group of the trade site's kind "count".
 */
/**
 * Lines and groups that are switched off are left out of what is sent:
 * they change nothing in the search, and on the trade site's page they
 * stood as a long list of greyed lines beside what was really asked for
 * (MN, 2026-12-30: "sehe ich auf der Trading Site, was sie versucht hat").
 */
function tidy(req: any): any {
  const groups = req && req.query && req.query.stats;
  if (!groups) return req;
  const out: any[] = [];
  for (let g = 0; g < groups.length; g++) {
    if (groups[g].disabled) continue;
    const filters = (groups[g].filters || []).filter((f: any) => !f.disabled);
    if (!filters.length && groups[g].type !== "and") continue;
    groups[g].filters = filters;
    out.push(groups[g]);
  }
  req.query.stats = out.length ? out : [{ type: "and", filters: [] }];
  return req;
}
function request(c: Checked, stats?: StatFilter[]): any {
  const p = preset(c);
  // A line the trade site has no number for cannot be asked: it must not
  // stop the whole search.
  const known = (x: StatFilter) => !!x.tradeId && x.tradeId.length > 0;
  const req: any = createTradeRequest(p.filters, (stats || p.stats).concat(nots.get(p) || []).filter(known), c.item);
  sanctFilter(c, req);
  fractFilter(c, req);
  socketFilter(c, req);
  valueFilter(c, req);
  // A wider search of the value estimate: its own lines, no choice groups.
  if (stats) return req;
  if (c.blank) blankFilters(c, req);
  // The choice groups: their lines are left out of the must-haves and
  // written as EE2 writes them, then put into one "count" group each.
  if (!req || !req.query) return req;
  const all = p.stats.concat(nots.get(p) || []).filter(known);
  const chosen = all.filter((x) => setNo(x) > 0 && !x.disabled);
  if (!chosen.length) return tidy(req);
  const must: any = createTradeRequest(p.filters, all.filter((x) => chosen.indexOf(x) < 0), c.item);
  req.query.stats = must && must.query ? must.query.stats : req.query.stats;
  for (let n = 1; n <= SETS; n++) {
    const list = anyStats(c, n);
    if (!list.length) continue;
    const part: any = createTradeRequest(p.filters, list, c.item);
    const lines: any[] = [];
    const groups = part && part.query && part.query.stats ? part.query.stats : [];
    for (let g = 0; g < groups.length; g++) {
      if (groups[g].type !== "and" && groups[g].type !== "count") continue;
      for (let i = 0; i < (groups[g].filters || []).length; i++) if (String(groups[g].filters[i].id).indexOf("pseudo.pseudo_number_of") !== 0) lines.push(groups[g].filters[i]);
    }
    if (lines.length) req.query.stats.push({ type: "count", value: { min: setMin(c, n) }, filters: lines });
  }
  return tidy(req);
}

/** Switches an item filter (item level, quality …) on or off, or sets its value. */
export function setFilter(key: string, disabled: boolean, value?: number) {
  if (!current) return view();
  if (key === "sanctified") {
    if (sanctOk(current)) current.noSanct = !disabled;
    return view();
  }
  if (key === "fractured") {
    if (sanctOk(current)) current.noFract = !disabled;
    return view();
  }
  const f = preset(current).filters as any;
  const v = f[key];
  if (v && typeof v === "object") {
    if ("disabled" in v || typeof v.value === "number") v.disabled = disabled;
    if (typeof value === "number" && typeof v.value === "number") v.value = value;
  }
  return view();
}

// The rarities a search can ask for where the item is no unique, in the
// order a click on the chip walks them.
const RARITIES = ["nonunique", "normal", "magic", "rare"];

/**
 * Which rarity is searched (MN, 2026-12-20: a Magic item found Rares; "I
 * must be able to set which one I look for", to sell crafting bases):
 * "nonunique", "normal", "magic" or "rare"; "next" takes the one after the
 * current. Uniques keep theirs.
 */
export function setRarity(value: string) {
  if (!current) return view();
  const r = preset(current).filters.rarity as any;
  if (!r || RARITIES.indexOf(r.value) < 0) return view();
  if (value === "next") r.value = RARITIES[(RARITIES.indexOf(r.value) + 1) % RARITIES.length];
  else if (RARITIES.indexOf(value) >= 0) r.value = value;
  return view();
}

/**
 * The rates page (MN, 2026-12-21: "einen Reiter mit Währungsumrechnungen
 * und Verläufen"): poe.ninja's currency overview of the league, the same
 * one request in 30 minutes the price check makes. { off: true } when
 * poe.ninja's prices are switched off.
 */
export async function rates(league: string): Promise<any> {
  if (!prefs.ninja) return { off: true };
  const lg = await leagues(league);
  if (!lg.selected) return { error: "The trade site gave no leagues" + (lg.error ? ": " + lg.error : "") };
  const t = await Ninja.load(lg.selected);
  const out = Ninja.rows(t);
  if (!out) return { error: Ninja.lastError || "poe.ninja gave no prices" };
  await pictured(out.list);
  return out;
}

/** Puts each entry's picture beside its name (one pass over the items). */
async function pictured(list: any[]) {
  if (!loaded) await load("en");
  const icon: Record<string, string> = {};
  const found = Array.from(Data.ITEMS_ITERATOR('"namespace": "ITEM"'));
  for (let k = 0; k < found.length; k++) if (icon[found[k].refName] === undefined) icon[found[k].refName] = pictureOf(found[k].icon);
  for (let i = 0; i < list.length; i++) list[i].icon = icon[list[i].name] || icon[String(list[i].name).replace(/ \(Level \d+\)$/, "")] || "";
}

/**
 * Lists of poe.ninja's overview besides the currencies (runes, emotions,
 * uncut gems …; MN, 2026-12-23), each entry with its worth, its last days
 * and whether to keep or sell it. { off: true } when switched off.
 */
export async function market(league: string, types: string[]): Promise<any> {
  if (!prefs.ninja) return { off: true };
  const lg = await leagues(league);
  if (!lg.selected) return { error: "The trade site gave no leagues" };
  const all: any = { league: lg.selected, at: 0, exalted: 0, chaos: 0, list: [], failed: [] };
  for (let i = 0; i < types.length; i++) {
    const out = Ninja.rows(await Ninja.list(lg.selected, types[i]));
    if (!out) { all.failed.push(types[i]); continue; }
    all.at = out.at; all.exalted = out.exalted; all.chaos = out.chaos;
    for (let k = 0; k < out.list.length; k++) {
      const r = out.list[k];
      // The divine orb everything is counted in stands in every list.
      if (types[i] !== "Currency" && r.id === "divine") continue;
      r.type = types[i];
      r.hold = Ninja.holding(r.change, r.spark, r.volume);
      all.list.push(r);
    }
  }
  if (!all.list.length) return { error: Ninja.lastError || "poe.ninja gave no prices" };
  await pictured(all.list);
  return all;
}
export const holding = Ninja.holding;

export function setPreset(id: string) {
  if (current && current.presets.presets.some((p) => p.id === id)) current.presets.active = id;
  return view();
}

// The trade site's colour numbers (EE2's TradeNumberColors) as names.
const LINE_COLOURS: Record<number, string> = {
  1: "augmented", 2: "unmet", 3: "physical", 4: "fire", 5: "cold", 6: "lightning", 7: "chaos",
  8: "unique", 25: "skill", 8729: "enchant", 8730: "fractured", 8731: "desecrated",
  8732: "sanctified", 8733: "mutated",
};

/**
 * A listed item as the trade site shows it (EE2's DisplayItem, made by
 * its parseFetchResult): title, then blocks of lines (values, requirements,
 * granted skills, enchants, runes, implicits, fractured, explicits …),
 * each line's text with its tier where the site gave one.
 */
/**
 * The pictures of items by their English names (the crafting helper's
 * guide): name -> address, "" where the data has none.
 */
export async function icons(names: string[]): Promise<Record<string, string>> {
  // The English data holds every item; a check may have loaded another language.
  if (!loaded) await load("en");
  // One pass over the data for all of them (a lookup per name reads it
  // through every time; the planner asks for a whole build at once).
  const out: Record<string, string> = {};
  const wanted: Record<string, boolean> = {};
  for (let i = 0; i < (names || []).length; i++) { wanted[String(names[i])] = true; out[String(names[i])] = ""; }
  const found = Array.from(Data.ITEMS_ITERATOR('"refName"'));
  for (let k = 0; k < found.length; k++) {
    const m = found[k];
    if (wanted[m.refName] && !out[m.refName]) out[m.refName] = pictureOf(m.icon);
  }
  return out;
}

/** An item's picture address ("" when the data has none). */
function pictureOf(icon: any): string {
  return typeof icon === "string" && icon.indexOf("https://") === 0 ? icon : "";
}

function shownItem(d: any) {
  if (!d) return null;
  const t = useI18n().t;
  const line = (l: any) => {
    const value = l.value === undefined || l.value === null ? "" : String(l.value);
    let text = String(l.text || "");
    if (text.indexOf("item.") === 0) {
      text = t(text, [value]);
      // "Critical Hit Chance: {0}%" with the site's "5.00%".
      text = text.split("%%").join("%");
    }
    else if (text.indexOf("{0}") >= 0) text = text.split("{0}").join(value);
    else if (value !== "") text = text + value;
    return { text: text.trim(), tier: l.tier ? String(l.tier) : "", colour: LINE_COLOURS[l.color] || "", affix: l.affix ? String(l.affix) : "", level: Number(l.level) > 0 ? Number(l.level) : 0, fractured: !!l.fractured };
  };
  // What a block's lines are, beyond the colour: said in words on each line.
  const MARKS: Record<string, string> = { fracturedMods: "Fractured", desecratedMods: "Desecrated", mutatedMods: "Mutated", veiledMods: "Unrevealed", enchantMods: "Enchant", runeMods: "Rune" };
  const keys = [
    "nameBlock", "itemProps", "grantSkill", "enchantMods", "runeMods", "implicitMods",
    "fracturedMods", "explicitMods", "desecratedMods", "mutatedMods", "veiledMods", "itemTags",
  ];
  const blocks: any[] = [];
  let fractured = false;
  for (let k = 0; k < keys.length; k++) {
    const list = d[keys[k]];
    if (!list || !list.length) continue;
    const lines = list.map(line);
    // EE2 leaves the requirements' "Requires" to its page.
    if (keys[k] === "itemProps") {
      for (let n = 0; n < list.length; n++) if (String(list[n].text || "").indexOf("item.") !== 0) lines[n].text = "Requires " + lines[n].text;
    }
    for (let n = 0; n < lines.length; n++) {
      lines[n].mark = lines[n].fractured || keys[k] === "fracturedMods" ? "Fractured" : MARKS[keys[k]] || "";
      if (lines[n].mark === "Fractured") { lines[n].fractured = true; fractured = true; }
    }
    blocks.push({ kind: keys[k], lines });
  }
  return { title: d.title || [], rarity: d.rarity || "", icon: pictureOf(d.icon && d.icon.url), blocks, fractured };
}

// ------------------------------------------------- what an item is worth

function askOf(r: any, one: string): Value.Ask {
  const known = ninjaNow ? ninjaNow.byId[r.priceCurrency] : null;
  const amount = r.priceAmount;
  const at = r.indexedAt ? Date.parse(r.indexedAt) : NaN;
  return {
    id: r.id,
    seller: r.accountName || "",
    div: !(amount > 0) || r.isMine ? null : known ? amount * known.div : !ninjaNow && r.priceCurrency === one ? amount : null,
    currency: r.priceCurrency,
    hours: isNaN(at) ? null : (Date.now() - at) / 3600000,
    instant: !!r.isInstantBuyout,
  };
}

/** One search's listings as asks. Without poe.ninja's rates only the most common currency counts. */
function asksOf(results: any[]): { asks: Value.Ask[]; one: string } {
  const count: Record<string, number> = {};
  let one = "";
  const list = results.filter((r) => r != null && !r.gone);
  if (!ninjaNow) {
    for (let i = 0; i < list.length; i++) {
      const cur = list[i].priceCurrency;
      if (!(list[i].priceAmount > 0)) continue;
      count[cur] = (count[cur] || 0) + 1;
      if (!one || count[cur] > count[one]) one = cur;
    }
  }
  return { asks: list.map((r) => askOf(r, one)), one };
}

/** One step of how the price was looked for. */
interface Step { text: string; sellers: number; least: boolean; why?: string }
interface Found { asks: Value.Ask[]; one: string; list: Value.Ask[]; bait: string[]; total: number; results: any[] }

function found(results: any[], total: number): Found {
  const a = asksOf(results);
  const s = Value.sellers(a.asks);
  return { asks: a.asks, one: a.one, list: s.asks, bait: s.bait, total, results };
}

/**
 * The estimate shown under "What it is worth": from the search itself
 * (`exact`) where it has sellers, else from a wider one (`wide`, `least`:
 * those items lack something, so it is a minimum). `any`: every copy of a
 * unique, whatever its rolls.
 */
function valueOf(exact: Found, wide: Found | null, least: boolean, any: Found | null, basis: string, steps: Step[]): any {
  const from = wide || exact;
  const chaos = !!ninjaNow && ninjaNow.chaos > 0 && Value.inChaos(from.asks);
  const money = (div: number | null, one = from.one) => {
    if (div === null) return null;
    if (!ninjaNow) return { amount: div, currency: one };
    if (chaos) return { amount: div * ninjaNow.chaos, currency: "chaos" };
    return div >= 1 ? { amount: div, currency: "divine" } : { amount: div * ninjaNow.exalted, currency: "exalted" };
  };
  const estimate = Value.middle(from.list, wide ? 12 : 5);
  const avg = Value.average(from.list);
  const sell = Value.ask(from.asks, from.list, estimate);
  return {
    basis,
    least,
    sellers: from.list.length,
    exact: exact.list.length ? { price: money(Value.middle(exact.list, 5), exact.one), n: exact.list.length } : null,
    similar: wide && wide.list.length ? { price: money(estimate), n: wide.list.length } : null,
    any: any && any.list.length ? { price: money(Value.middle(any.list, 5), any.one), n: any.list.length } : null,
    average: avg ? { price: money(avg.div), low: money(avg.low), high: money(avg.high), n: avg.n } : null,
    ask: sell ? { quick: money(sell.quick), recent: sell.recent, patient: money(sell.patient) } : null,
    steps,
  };
}

const ENOUGH = 3;

/** How much a line says about the price: skill levels, Spirit and speed first, then the item's values, then high tiers. */
function weight(s: StatFilter): number {
  if (Value.isKeyLine(s.statRef)) return 4;
  const tag = s.tag as string;
  if (tag === "property") return /DPS|Armour|Evasion|Energy Shield|Runic Ward|Spirit/.test(s.statRef) ? 3 : 1;
  if (tag === "implicit" || tag === "rune" || tag === "added-rune" || tag === "enchant") return 0.2;
  let best = 0;
  const src = s.sources || [];
  for (let i = 0; i < src.length; i++) if (typeof src[i].modifier.info.tier === "number") best = Math.max(best, 3 - src[i].modifier.info.tier!);
  return best > 0 ? best : tag === "pseudo" ? 0.8 : 0.5;
}

/** A copy of the lines where only `keep` are ticked, at `f` of their roll (key lines stay as asked). */
function widened(stats: StatFilter[], keep: StatFilter[], f: number): StatFilter[] {
  return stats.map((s) => {
    const on = keep.indexOf(s) >= 0;
    const out: StatFilter = { ...s, disabled: !on };
    if (!on || !s.roll) return out;
    const roll = { ...s.roll };
    if (f < 1 && !Value.isKeyLine(s.statRef)) {
      if (typeof roll.min === "number") roll.min = Math.min(roll.min, Value.lowered(roll.value, f, roll.dp));
      if (typeof roll.max === "number") roll.max = Math.max(roll.max, Value.lowered(roll.value, f, roll.dp, true));
    }
    out.roll = roll;
    return out;
  });
}

/** The wider searches for an item whose own search found too few sellers, in order. */
function ladder(c: Checked): Array<{ text: string; stats: StatFilter[]; least: boolean; basis: string }> {
  const stats = preset(c).stats;
  const on = stats.filter((s) => !s.disabled);
  if (!on.length) return [];
  const none = widened(stats, [], 1);
  if (c.item.rarity === ItemRarity.Unique) return [{ text: "Every copy, whatever its rolls", stats: none, least: false, basis: "copies" }];
  const sorted = on.slice().sort((a, b) => weight(b) - weight(a));
  let strong = sorted.filter((s) => weight(s) >= 1);
  if (!strong.length) strong = sorted;
  const n = strong.length;
  const out = [{ text: n === on.length ? "The same lines, rolls a little lower" : n === 1 ? "The strongest line, a little lower" : "The " + n + " strongest lines, a little lower", stats: widened(stats, strong, 0.8), least: n * 2 < on.length, basis: "similar" }];
  if (n >= 4) out.push({ text: "Without the weakest of them", stats: widened(stats, strong.slice(0, n - 1), 0.7), least: true, basis: "similar" });
  if (n >= 3) out.push({ text: "Only the two strongest lines", stats: widened(stats, strong.slice(0, 2), 0.8), least: true, basis: "core" });
  // Nobody at all: what the bare base costs, the floor its mods add to.
  out.push({ text: "The same without any lines", stats: none, least: true, basis: "floor" });
  return out;
}

/** The names of the lines a step of the ladder kept (for the window). */
function keptLines(stats: StatFilter[]): string[] {
  return stats.filter((s) => !s.disabled).map((s) => s.text.replace("#", s.roll ? String(s.roll.min === undefined || s.roll.min === "" ? s.roll.max : s.roll.min) : "#"));
}

function trade(r: any) {
  const norm = Ninja.normalised(ninjaNow, r.priceAmount, r.priceCurrency);
  return {
    id: r.id,
    norm,
    // The price in the other two of chaos, exalted and divine.
    conv: Ninja.inAll(ninjaNow, r.priceAmount, r.priceCurrency),
    item: shownItem(r.displayItem),
    // The listed item's base: the window learns a base's picture from it.
    base: String(r.baseType || ""),
    amount: r.priceAmount,
    currency: r.priceCurrency,
    times: r.listedTimes || 1,
    stack: r.stackSize || 0,
    account: prefs.showSeller === "ign" ? (r.ign || r.accountName) : prefs.showSeller === "" ? "" : r.accountName,
    status: r.accountStatus,
    age: r.relativeDate,
    itemLevel: r.itemLevel || "",
    quality: r.quality || "",
    level: r.level || "",
    corrupted: !!r.corrupted,
    // EE2 marks a Sanctified listing by a tag in the site's sanctified colour.
    sanctified: !!(r.displayItem && (r.displayItem.itemTags || []).some((t: any) => t.color === 8732)),
    // A fractured mod can never be changed: said on the row.
    fractured: !!r.fracturedItem || !!(r.displayItem && ["fracturedMods", "explicitMods", "desecratedMods"].some((k) => (r.displayItem[k] || []).some((l: any) => k === "fracturedMods" || l.fractured))),
    instant: !!r.isInstantBuyout,
    mine: !!r.isMine,
  };
}

/**
 * Searches the trade site for the checked item with the filters as they
 * are. `update(result)` gets each step (listings come in tens).
 */
export async function search(update: (r: any) => void): Promise<any> {
  const c = current;
  if (!c) return { error: "nothing" };
  const run = ++c.run;
  const p = preset(c);
  const kind = api(c);
  ninjaNow = prefs.ninja ? await Ninja.load(p.filters.trade.league) : null;
  if (run !== c.run || current !== c) return null;
  const ninja = Ninja.priceOf(ninjaNow, c.item.info.refName);
  if (kind === "bulk") {
    try {
      const have = ["exalted", "divine"];
      const res = await execBulkSearch(c.item, p.filters, have, { accountName: AppConfig().accountName });
      if (run !== c.run || current !== c) return null;
      const firstGroup = res.find((g) => g && g.queryId);
      lastBulk = firstGroup ? { league: p.filters.trade.league, id: firstGroup.queryId } : null;
      const out = {
        kind,
        done: true,
        ninja,
        groups: res.filter((g) => g).map((g) => ({
          have: g!.haveTag,
          total: g!.total,
          listed: g!.listed.map((r) => ({
            rate: r.itemAmount ? r.exchangeAmount / r.itemAmount : 0,
            norm: Ninja.normalised(ninjaNow, r.itemAmount ? r.exchangeAmount / r.itemAmount : 0, g!.haveTag),
            conv: Ninja.inAll(ninjaNow, r.itemAmount ? r.exchangeAmount / r.itemAmount : 0, g!.haveTag),
            exchangeAmount: r.exchangeAmount,
            itemAmount: r.itemAmount,
            stock: r.stock,
            account: prefs.showSeller === "ign" ? (r.ign || r.accountName) : prefs.showSeller === "" ? "" : r.accountName,
            status: r.accountStatus,
            age: r.relativeDate,
            mine: r.isMine,
          })),
        })),
      };
      update(out);
      return out;
    } catch (e) {
      const out = { kind, done: true, error: String((e as Error).message || e) };
      update(out);
      return out;
    }
  }
  // As EE2's trade-api.ts (useTradeApi), without Vue's computed values:
  // the first twenty at once, then tens until enough sellers show.
  const fetched: PricingResult[] = [];
  let total = 0;
  // The estimate, once the search is in (null while it is not).
  let value: any = null;
  let bait: string[] = [];
  let widening = false;
  // The wider search the estimate stands on, its listings shown as the
  // direct ones are (MN, 2026-12-24: "die gegenstände sehen ... mit denen
  // verglichen wird").
  let similar: { text: string; lines: string[]; total: number; found: Found } | null = null;
  const snapshot = (done: boolean, error = "") => ({
    kind, done, error, total, ninja, value, widening,
    listed: grouped(fetched).map((r) => ({ ...trade(r), bait: bait.indexOf(r.id) >= 0 })),
    similar: similar ? {
      text: similar.text,
      lines: similar.lines,
      total: similar.total,
      listed: grouped(similar.found.results).map((r) => ({ ...trade(r), bait: similar!.found.bait.indexOf(r.id) >= 0 })),
    } : null,
  });
  try {
    const result = await requestTradeResultList(request(c), p.filters.trade.league);
    if (run !== c.run || current !== c) return null;
    total = result.total;
    update(snapshot(false));
    const opts = { accountName: AppConfig().accountName };
    const r1 = result.result.length > 0 ? requestResults(result.id, result.result.slice(0, 10), opts) : Promise.resolve([] as PricingResult[]);
    const r2 = result.result.length > 10 ? requestResults(result.id, result.result.slice(10, 20), opts) : Promise.resolve([] as PricingResult[]);
    const first = await r1;
    fetched.push(...first);
    const second = await r2;
    fetched.push(...second);
    if (run !== c.run || current !== c) return null;
    update(snapshot(false));
    let count = 20;
    for (;;) {
      const g = grouped(fetched);
      const notGrouped = g.reduce((n, r) => (r.listedTimes <= 2 ? n + 1 : n), 0);
      if (!((notGrouped < MIN_NOT_GROUPED || g.length < MIN_GROUPED) && count < result.result.length && count < API_FETCH_LIMIT)) break;
      const more = await requestResults(result.id, result.result.slice(count, count + 10), opts);
      if (run !== c.run || current !== c) return null;
      fetched.push(...more);
      count += 10;
      update(snapshot(false));
    }
  } catch (e) {
    if (run !== c.run || current !== c) return null;
    const out = snapshot(true, String((e as Error).message || e));
    update(out);
    return out;
  }
  // What it is worth: from these sellers, or from wider searches where
  // they are too few (each asks the trade site once more, within its limits).
  const own = found(fetched, total);
  bait = own.bait;
  const ticked = p.stats.some((s) => !s.disabled);
  const unique = c.item.rarity === ItemRarity.Unique;
  const plain = c.item.rarity === ItemRarity.Normal || c.item.isUnidentified || !p.stats.length;
  let basis = ticked || plain || unique ? "exact" : "base";
  const steps: Step[] = [{ text: ticked ? "Your ticked lines" : plain || unique ? "This item" : "The base, no line ticked", sellers: own.list.length, least: basis === "base" }];
  value = valueOf(own, null, basis === "base", null, basis, steps);
  // The person's own list of wanted mods is searched as it stands.
  const byHand = !!c.blank || p.stats.some((s) => added.has(s));
  const rungs = byHand || !(c.item.rarity === ItemRarity.Rare || c.item.rarity === ItemRarity.Magic || unique) ? [] : ladder(c);
  if (rungs.length && (unique || own.list.length < ENOUGH)) {
    widening = true;
    update(snapshot(true));
    let wide: Found | null = null;
    let any: Found | null = null;
    let least = false;
    let kept: string[] = [];
    for (let i = 0; i < rungs.length; i++) {
      const rung = rungs[i];
      // The bare base only where nothing at all was found.
      if (rung.basis === "floor" && (wide || own).list.length > 0) break;
      let f: Found;
      try {
        try {
          f = await wider(request(c, rung.stats), p.filters.trade.league);
        } catch (e) {
          // The site's request limit: a short wait is waited out, once.
          const wait = /Retry after (\d+) second/.exec(String((e as Error).message || e));
          if (!wait || Number(wait[1]) > 12) throw e;
          await new Promise<void>((done) => { gcHost.timer((Number(wait[1]) + 1) * 1000, () => done()); });
          if (run !== c.run || current !== c) return null;
          f = await wider(request(c, rung.stats), p.filters.trade.league);
        }
      } catch (e) {
        if (run !== c.run || current !== c) return null;
        // Mostly the site's request limit: what is known so far stands.
        steps.push({ text: rung.text, sellers: -1, least: rung.least, why: String((e as Error).message || e) });
        break;
      }
      if (run !== c.run || current !== c) return null;
      steps.push({ text: rung.text, sellers: f.list.length, least: rung.least });
      if (unique) {
        any = f;
        // Too few copies rolled like it: every copy; a good roll is worth more than the middle one.
        if (own.list.length < ENOUGH && f.list.length > own.list.length) {
          const rolls = rollsOf(c);
          wide = f; basis = rung.basis; least = !!rolls && rolls.pct >= 60;
        }
        if (f.list.length) similar = { text: rung.text, lines: [], total: f.total, found: f };
      } else if (f.list.length > (wide || own).list.length) {
        wide = f; basis = rung.basis; least = rung.least; kept = keptLines(rung.stats);
        similar = { text: rung.text, lines: kept, total: f.total, found: f };
      }
      value = valueOf(own, wide, least, any, basis, steps);
      value.lines = kept;
      if (unique || (wide || own).list.length >= ENOUGH) break;
      update(snapshot(true));
    }
    widening = false;
  }
  const out = snapshot(true);
  update(out);
  return out;
}

/** One wider search: its first ten listings, ten more while they come from too few sellers. */
async function wider(req: any, league: string): Promise<Found> {
  const result = await requestTradeResultList(req, league);
  const opts = { accountName: AppConfig().accountName };
  const got: any[] = [];
  let f = found(got, result.total);
  for (let at = 0; at < 20 && at < result.result.length; at += 10) {
    got.push(...(await requestResults(result.id, result.result.slice(at, at + 10), opts)));
    f = found(got, result.total);
    if (f.list.length >= 6) break;
  }
  return f;
}

const API_FETCH_LIMIT = 100;
const MIN_NOT_GROUPED = 7;
const MIN_GROUPED = 10;

// trade-api.ts's groupedResults: one seller's same price (or their next
// listings) counted as one line.
function grouped(results: PricingResult[]) {
  const out: Array<PricingResult & { listedTimes: number }> = [];
  for (const result of results) {
    if (result == null) break;
    if (out.length === 0) { out.push(Object.assign({ listedTimes: 1 }, result)); continue; }
    const existing = out.find(
      (added, idx) =>
        (added.accountName === result.accountName && added.priceCurrency === result.priceCurrency && added.priceAmount === result.priceAmount) ||
        (added.accountName === result.accountName && out.length - idx <= 2),
    );
    if (existing) {
      if (existing.stackSize) existing.stackSize += result.stackSize!;
      else existing.listedTimes += 1;
    } else {
      out.push(Object.assign({ listedTimes: 1 }, result));
    }
  }
  return out;
}

let lastBulk: { league: string; id: string } | null = null;

/**
 * The trade site's page for this search (EE2's "open on the trade site"),
 * opened in the person's browser only when they click it.
 */
export function tradeLink(): string {
  const c = current;
  if (!c) return "";
  const p = preset(c);
  const league = encodeURIComponent(p.filters.trade.league);
  if (api(c) === "bulk") {
    return lastBulk && lastBulk.league === p.filters.trade.league
      ? `https://www.pathofexile.com/trade2/exchange/poe2/${league}/${encodeURIComponent(lastBulk.id)}`
      : `https://www.pathofexile.com/trade2/exchange/poe2/${league}`;
  }
  const req: any = request(c);
  // The trade site's page shows a filter group without "disabled": false
  // unticked (MN, 0.8.55: Evasion Rating's max under Equipment Filters).
  const groups = (req && req.query && req.query.filters) || {};
  for (const k of Object.keys(groups)) if (groups[k] && typeof groups[k] === "object" && groups[k].disabled === undefined) groups[k].disabled = false;
  const q = JSON.stringify(req);
  return `https://www.pathofexile.com/trade2/search/poe2/${league}?q=${encodeURIComponent(q)}`;
}

/** One search of the build planner's, through the price check's rate limits. */
async function plannerSearch(body: any, league: string, again = false): Promise<{ id: string; total: number; result: string[] }> {
  // A new search is refused while the trade site's limits are used up
  // ("Retry after N seconds"); the second try of one search waits its turn.
  if (!again) {
    preventQueueCreation([
      { count: 1, limiters: RATE_LIMIT_RULES.SEARCH },
      { count: 1, limiters: RATE_LIMIT_RULES.FETCH },
    ]);
  }
  await RateLimiter.waitMulti(RATE_LIMIT_RULES.SEARCH);
  const response = await Host.proxy(`${getTradeEndpoint()}/api/trade2/search/${league}`, {
    method: "POST",
    headers: { "Accept": "application/json", "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  adjustRateLimits(RATE_LIMIT_RULES.SEARCH, response.headers as any);
  const data = await response.json();
  if (data.error) throw new Error(data.error.message);
  return { id: String(data.id || ""), total: Number(data.total) || 0, result: Array.isArray(data.result) ? data.result : [] };
}

/**
 * The build planner's search for a slot (Path of Building's weighted
 * search, made in the planner's engine): the search and its first listings
 * as the trade site answers them, with each price in divine orbs where
 * poe.ninja knows the currency. Sent only when the person presses "Find
 * offers" (MN, 2026-12-13).
 */
export async function plannerOffers(query: string, league: string, count: number): Promise<any> {
  let body: any;
  try { body = JSON.parse(query); } catch (e) { return { error: "That is not a search" }; }
  if (!body || !body.query || !league) return { error: "No league chosen" };
  try {
    let found = await plannerSearch(body, league);
    // Nothing reaches the lowest sum PoB asked for: once more without it.
    const sum = Array.isArray(body.query.stats) ? body.query.stats[0] : null;
    if (found.result.length === 0 && sum && sum.type === "weight" && sum.value && sum.value.min > 0) {
      sum.value = {};
      found = await plannerSearch(body, league, true);
    }
    const ids = found.result.slice(0, Math.max(1, Math.min(count || 20, 30)));
    const table = prefs.ninja ? await Ninja.load(league) : null;
    const bodies: string[] = [];
    const prices: Array<{ id: string; div: number | null; indexed: string; online: boolean }> = [];
    for (let i = 0; i < ids.length; i += 10) {
      await RateLimiter.waitMulti(RATE_LIMIT_RULES.FETCH);
      const response = await Host.proxy(`${getTradeEndpoint()}/api/trade2/fetch/${ids.slice(i, i + 10).join(",")}?query=${found.id}`);
      adjustRateLimits(RATE_LIMIT_RULES.FETCH, response.headers as any);
      const text = await response.text();
      const data = JSON.parse(text);
      if (data.error) throw new Error(data.error.message);
      bodies.push(text);
      const got: any[] = Array.isArray(data.result) ? data.result : [];
      for (let k = 0; k < got.length; k++) {
        const r = got[k];
        const price = r && r.listing && r.listing.price;
        if (!price) continue;
        const known = table ? table.byId[price.currency] : null;
        prices.push({
          id: String(r.id), div: known && price.amount > 0 ? price.amount * known.div : null,
          indexed: String(r.listing.indexed || ""), online: !!(r.listing.account && r.listing.account.online),
        });
      }
    }
    return {
      id: found.id, total: found.total, bodies, prices, error: "",
      link: `https://www.pathofexile.com/trade2/search/poe2/${encodeURIComponent(league)}/${encodeURIComponent(found.id)}`,
    };
  } catch (e) {
    return { error: String((e as Error).message || e) };
  }
}

/** Forgets the checked item. */
export function clear() {
  if (current) current.run++;
  current = null;
}
