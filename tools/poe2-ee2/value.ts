// What an item is worth, from the trade site's listings: one price per
// seller, bait left out, the middle instead of the single cheapest, and
// what to ask for a quick sale or with patience. Adapted from 9SKY Overlay
// (github.com/berkayerdinc/9sky-overlay, src/trade.mjs, GPL-3.0-only), so
// this file is GPL-3.0-only. Pure functions: nothing is asked here.

/** One listing as the estimate needs it. */
export interface Ask {
  id: string;
  seller: string;
  /** The price in divine orbs, or in the one currency all are in without rates; null when unknown. */
  div: number | null;
  currency: string;
  /** Hours since it was listed; null when unknown. */
  hours: number | null;
  /** Instant buyout: anyone could have bought it since. */
  instant: boolean;
}

const MAIN: Record<string, boolean> = { exalted: true, divine: true, chaos: true };

/**
 * Each seller's cheapest listing, cheapest first, without bait: listings
 * far under the next sellers' middle ("1 chance"), and small currencies
 * where three sellers ask chaos, exalted or divine. An instant buyout that
 * has stood for an hour is no bait. `bait` holds the ids left out.
 */
export function sellers(asks: Ask[]): { asks: Ask[]; bait: string[] } {
  const by: Record<string, Ask> = {};
  for (let i = 0; i < asks.length; i++) {
    const a = asks[i];
    if (a.div === null || !(a.div > 0)) continue;
    const key = a.seller ? "s:" + a.seller : "i:" + a.id;
    if (!by[key] || by[key].div! > a.div) by[key] = a;
  }
  let list = Object.keys(by).map((k) => by[k]).sort((a, b) => a.div! - b.div!);
  const bait: string[] = [];
  const main = list.filter((a) => MAIN[a.currency]);
  if (main.length >= 3) {
    const floor = main[0].div!;
    // Only those under the others are called bait; dear ones just don't count.
    list.forEach((a) => { if (!MAIN[a.currency] && a.div! < floor) bait.push(a.id); });
    list = main;
  }
  // At most a third: a steep market is no row of baits.
  let most = Math.floor(list.length / 3);
  while (list.length >= 4 && most-- > 0) {
    const next = list.slice(1, 6).map((a) => a.div!);
    const mid = next[Math.floor((next.length - 1) / 2)];
    const first = list[0];
    if (first.div! >= mid * 0.4) break;
    if (first.instant && MAIN[first.currency] && first.hours !== null && first.hours > 1) break;
    bait.push(first.id);
    list = list.slice(1);
  }
  return { asks: list, bait };
}

/** The middle of the cheapest `n` (the lower one of two). */
export function middle(list: Ask[], n: number): number | null {
  const v = list.slice(0, n);
  return v.length ? v[Math.floor((v.length - 1) / 2)].div : null;
}

/** The sellers' average without the outer quarters, and the whole range. */
export function average(list: Ask[]): { div: number; low: number; high: number; n: number } | null {
  const head = list.slice(0, 12);
  if (head.length < 2) return null;
  const cut = Math.floor(head.length / 4);
  const mid = head.slice(cut, head.length - cut);
  let sum = 0;
  for (let i = 0; i < mid.length; i++) sum += mid[i].div!;
  return { div: sum / mid.length, low: head[0].div!, high: head[head.length - 1].div!, n: head.length };
}

const RECENT = 72;

/**
 * What to ask: `quick` is the cheapest listing of the last three days (old
 * ones that never sold are too dear), or the estimate; `patient` the upper
 * middle of the asks where that is clearly more.
 */
export function ask(asks: Ask[], list: Ask[], estimate: number | null): { quick: number; recent: boolean; patient: number | null } | null {
  const floor = list.length ? list[0].div! * 0.98 : 0;
  let quick: number | null = null;
  for (let i = 0; i < asks.length; i++) {
    const a = asks[i];
    if (a.div === null || !(a.div > 0) || a.div < floor || a.hours === null || a.hours >= RECENT) continue;
    if (quick === null || a.div < quick) quick = a.div;
  }
  const recent = quick !== null;
  if (quick === null) quick = estimate;
  if (quick === null) return null;
  const head = list.slice(0, 12);
  const upper = head.length ? head[Math.min(head.length - 1, Math.ceil(head.length * 0.75) - 1)].div! : null;
  return { quick, recent, patient: upper !== null && upper > quick * 1.08 ? upper : null };
}

/** Whether more than half of at least three sellers ask for chaos. */
export function inChaos(asks: Ask[]): boolean {
  const seen: Record<string, boolean> = {};
  let all = 0;
  let chaos = 0;
  for (let i = 0; i < asks.length; i++) {
    const a = asks[i];
    if (a.div === null || !a.seller || seen[a.seller]) continue;
    seen[a.seller] = true;
    all++;
    if (a.currency === "chaos") chaos++;
  }
  return all >= 3 && chaos / all > 0.5;
}

/** Lines that set the price on their own: a wider search never lowers or drops them. */
const KEY = /to Level of all .*Skills|\bto Spirit\b|increased Movement Speed/i;
export function isKeyLine(ref: string): boolean {
  return KEY.test(ref);
}

/** A searched bound at `f` of the roll (small whole numbers, like skill levels, stay). */
export function lowered(value: number, f: number, dp: boolean, upper = false): number {
  if (!dp && Math.abs(value) <= 5) return value;
  const g = (value < 0) !== upper ? 2 - f : f;
  const v = value * g;
  if (dp) return (upper ? Math.ceil(v * 100 - 1e-6) : Math.floor(v * 100 + 1e-6)) / 100;
  return upper ? Math.ceil(v - 1e-6) : Math.floor(v + 1e-6);
}
