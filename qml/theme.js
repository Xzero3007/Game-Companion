.pragma library
.import GameCompanion as GC
// Colours and type of the Edge HUD design. A control shows its state in
// the accent (gold); blue is allowed elsewhere (chat names, item grades).
// While Path of Exile 2 runs, the class look (qml/poe2/ClassLook.qml) may put
// the ascendancy's colour in gold's place: functions, so bindings follow.
function accent() { return GC.Companion.classAccent || "#e0a526" }
function accentLight() { return GC.Companion.classAccentLight || "#f2c46b" }
/// The accent as a ground: see-through by `alpha`.
function tint(alpha) { const c = Qt.color(accent()); return Qt.rgba(c.r, c.g, c.b, alpha) }
var red = "#d6453d"
var purple = "#9b6be8"
var purpleText = "#c4a8f0"

// White and grey text: functions taking `hud` (true in the bar and the
// player row under it, which the user may darken: Settings → Display;
// panels stay as designed), so that bindings follow the setting.
function shade(hex, level) {
    const c = Qt.color(hex)
    return Qt.rgba(c.r * level, c.g * level, c.b * level, c.a)
}
function textShade(hex, hud) { return hud ? shade(hex, GC.Companion.textLevel) : hex }
function text(hud) { return textShade("#ffffff", hud) }
function textSoft(hud) { return textShade("#dddbe3", hud) }
function muted(hud) { return textShade("#c0bdc9", hud) }
function dim(hud) { return textShade("#a7a4b1", hud) }
// The gold in the bar and the player row, darkened as the user set it.
function accentFor(hud) { return hud ? shade(accent(), GC.Companion.accentLevel) : accent() }

// Almost see-through panels (under half): text gets a dark outline all
// round (Text.Outline) so it stays readable over a light game; a shadow
// on one side was not enough over a bright sky.
var shadow = Qt.rgba(0, 0, 0, 0.9)
function textStyle() { return GC.Companion.alpha < 0.5 ? 1 : 0 }
var track = "#4a4752"
var trackDark = "#2a2830"
// The looks to choose from (MN, 2026-12-23; Settings → Display): the panel's
// ground, and the see-through light a card and a header lay over it.
var TONES = {
    neutral: { ground: [20, 21, 27], light: [255, 255, 255], card: 0.055, header: 0.06 },
    slate: { ground: [25, 30, 40], light: [155, 190, 250], card: 0.1, header: 0.085 },
    warm: { ground: [30, 27, 23], light: [170, 147, 123], card: 0.1, header: 0.105 }
}
function tone(id) { return TONES[id || GC.Companion.tone] || TONES.neutral }
function toned(rgb, alpha) { return Qt.rgba(rgb[0] / 255, rgb[1] / 255, rgb[2] / 255, alpha) }
function card(id) { const t = tone(id); return toned(t.light, t.card) }
function headerTint(id) { const t = tone(id); return toned(t.light, t.header) }
// A menu's or a small window's ground: solid, a step above the panel's.
function menu() { return Qt.lighter(toned(tone().ground, 1), 1.12) }
// The grounds step up in brightness (MN, 2026-12-23: "leicht andere töne
// von schwarz damit es besser leserlich wird"): the panel, its header, a
// card in it, a control's edge.
var divider = Qt.rgba(1, 1, 1, 0.13)
var rowLine = Qt.rgba(1, 1, 1, 0.08)
var edge = "#5b5868"

var display = "Rajdhani"
var body = "Inter"

// The panels' dark ground, as solid as the user set it (0.05 to 1).
function panel(alpha, id) { return toned(tone(id).ground, alpha) }
