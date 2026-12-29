//! The sound module ("Sonar light" in Game Companion; plan: the project
//! folder's sound/ and the doc "Sound-Modul: Bauplan", MN 2026-11-15).
//!
//! Four channels (game, chat, media, music) as virtual outputs with their
//! own EQ, a microphone chain (echo cancellation, rnnoise with its voice
//! gate, a voice EQ) that comes out as "Game Companion Mikro", and a stream
//! mix for OBS.
//!
//! All sound work runs in PipeWire's own code: Game Companion starts
//! `pipewire -c <file>` as a child (a client hosting the filter chains, as
//! PipeWire's own filter-chain examples do). Nothing is written to
//! ~/.config/pipewire, the system's PipeWire is never restarted, and the
//! chains end with the app (PR_SET_PDEATHSIG): apps then play to the
//! default device again. Game Companion only moves streams (`pactl`) and
//! changes values (`pw-cli set-param`), on its own worker thread.
//!
//! Lessons from MN's logs (EasyEffects with 20 filters: 2 ms per cycle and
//! dropouts; without: 0.04 ms and none): few, cheap filters; no
//! DeepFilterNet, nothing with look-ahead.

use std::collections::BTreeMap;
use std::fmt::Write as _;
use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};
use serde_json::Value;

/// The channels: key, node name, shown name.
pub const CHANNELS: [(&str, &str, &str); 4] = [
    ("game", "sonar_game", "Game Companion Spiel"),
    ("chat", "sonar_chat", "Game Companion Chat"),
    ("media", "sonar_media", "Game Companion Medien"),
    ("music", "sonar_music", "Game Companion Musik"),
];

/// The EQ's bands: name, filter, frequency (Hz), Q. As in Sonar light.
pub const BANDS: [(&str, &str, f64, f64); 5] = [
    ("b1", "bq_lowshelf", 80.0, 0.7),
    ("b2", "bq_peaking", 250.0, 1.0),
    ("b3", "bq_peaking", 1000.0, 1.0),
    ("b4", "bq_peaking", 3500.0, 1.0),
    ("b5", "bq_highshelf", 9000.0, 0.7),
];

/// Built-in presets: pre-gain, then the five bands, in dB. Sonar light's
/// bands with less pre-gain: its Bass-Boost (pre −5, 80 Hz +6) left the
/// bass where it was and made the rest 5 dB quieter (measured on the bench;
/// MN, 2026-11-16: "es wird nur leiser").
pub const PRESETS: [(&str, [f64; 6]); 5] = [
    ("Flat", [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]),
    ("Bass-Boost", [-2.0, 8.0, 4.0, 0.0, 0.0, 1.0]),
    ("Racing", [-2.0, 4.0, 1.0, -1.0, 2.0, 2.0]),
    ("Sprache", [-1.0, -4.0, -1.0, 1.0, 3.0, 1.0]),
    ("Film", [-1.0, 3.0, 0.0, 0.0, 2.0, 1.0]),
];

/// The echo canceller's reference: it listens to the default output's
/// monitor (monitor mode). Played sound never runs through the canceller:
/// with the old sink in between, everything heard was distorted on MN's
/// UR22 (2026-11-16, 0.8.60).
pub const ECHO_REF: &str = "gc_aec.reference";
pub const MIC: &str = "gc_mic";
/// The mic chain's end in the chains' child, linked by us to the front's
/// `MIC_FEED`, which plays into `MIC`. The front never restarts with the
/// chains, so OBS and Legcord keep `gc_mic` (MN, 2026-11-16: OBS lost
/// the mic after every change).
pub const MIC_RAW: &str = "gc_mic.raw";
pub const MIC_FEED: &str = "gc_mic.feed";
/// The stream mix: OBS records the source `gc_stream`; the sources play
/// into the sink `gc_stream_in`.
pub const STREAM: &str = "gc_stream";
pub const STREAM_IN: &str = "gc_stream_in";
/// The child's PipeWire client name; its own nodes are never moved.
pub const CLIENT: &str = "game-companion-sound";
const RNNOISE: &str = "/usr/lib/ladspa/librnnoise_ladspa.so";
const SC4M: &str = "/usr/lib/ladspa/sc4m_1916.so";

// ------------------------------------------------------------ settings ----

/// settings.json → "sound".
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct SoundSettings {
    /// The module runs (channels exist while Game Companion runs).
    pub on: bool,
    pub channels: BTreeMap<String, Channel>,
    /// -100 only game, 0 both full, 100 only chat.
    pub chatmix: i32,
    /// Fixed choices: program (binary or app name) → channel key.
    pub routes: BTreeMap<String, String>,
    /// Own presets, by name.
    pub presets: BTreeMap<String, [f64; 6]>,
    /// Own mic presets (the five voice bands), by name.
    pub mic_presets: BTreeMap<String, [f64; 5]>,
    pub mic: Mic,
    pub stream: StreamMix,
    /// Clean up the others' voices: rnnoise on the CHAT channel (MN,
    /// 2026-11-29: fans and hum of the people in the Discord call).
    pub voices: Voices,
    /// ~/.config/sonar was looked at once.
    pub took_sonar: bool,
}

impl Default for SoundSettings {
    fn default() -> Self {
        let channels = CHANNELS
            .iter()
            .map(|(k, _, _)| (k.to_string(), Channel { preset: if *k == "chat" { "Sprache" } else { "Flat" }.into(), ..Channel::default() }))
            .collect();
        Self { on: false, channels, chatmix: 0, routes: BTreeMap::new(), presets: BTreeMap::new(), mic_presets: BTreeMap::new(), mic: Mic::default(), stream: StreamMix::default(), voices: Voices::default(), took_sonar: false }
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Channel {
    /// A preset's name, or "" for own values (`eq`).
    pub preset: String,
    /// Own values when `preset` is "": pre-gain and five bands, dB.
    pub eq: [f64; 6],
    /// Percent, 0 to 150.
    pub volume: u32,
}

impl Default for Channel {
    fn default() -> Self {
        Self { preset: "Flat".into(), eq: [0.0; 6], volume: 100 }
    }
}

/// Clean up the others' voices: what is heard from Legcord, Discord and
/// Vesktop (the CHAT channel) goes through rnnoise. Off: not in the chain
/// at all (no CPU); the switch restarts the chains, the strength is live.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Voices {
    pub on: bool,
    /// 0 (light) to 100 (strong), see `voices_values`.
    pub strength: u32,
}

/// Where Strength starts (the text says "start around 60 %").
pub const VOICES_STRENGTH: u32 = 60;

impl Default for Voices {
    fn default() -> Self {
        Self { on: false, strength: VOICES_STRENGTH }
    }
}

/// rnnoise's settings for a Strength (0 to 100): (dry mix 0..1, VAD
/// threshold %). With the plugin's "Dry Mix" (noise-suppression-for-voice
/// after 1.10, the dry signal lined up with the filtered one inside the
/// plugin) the lower part blends the voice back in: 0 % keeps 70 % of the
/// original, 70 % none. Above 70 % the voice gate closes between words,
/// up to 60 % voice likelihood at 100 %. Without "Dry Mix" nothing can be
/// blended (mixing outside the plugin would comb: its delay depends on the
/// block size in 1.10), so Strength only sets the gate, from 30 % up.
pub fn voices_values(strength: u32, dry_mix: bool) -> (f64, f64) {
    let s = f64::from(strength.min(100));
    if dry_mix {
        let dry = if s < 70.0 { 0.7 * (1.0 - s / 70.0) } else { 0.0 };
        let vad = if s > 70.0 { (s - 70.0) * 2.0 } else { 0.0 };
        (dry, vad)
    } else {
        (0.0, ((s - 30.0).max(0.0) * 60.0 / 70.0).min(60.0))
    }
}

/// How long the chat's voice gate stays open after a word (ms).
const VOICES_GRACE_MS: u32 = 300;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Mic {
    pub on: bool,
    /// The microphone's PipeWire node name (a hardware source).
    pub device: String,
    /// Which input carries it: "FL"/"FR" (stereo profiles) or "AUX0"/"AUX1"
    /// (Pro Audio).
    pub channel: String,
    /// Echo cancellation (speakers instead of a headset).
    pub echo: bool,
    /// rnnoise's voice gate: open above this voice likelihood (%).
    pub threshold: f64,
    /// How long it stays open after the last word (ms).
    pub grace: u32,
    /// Clean up: a high-pass at 80 Hz (hum and rumble out).
    pub voice: bool,
    /// Even out: swh's sc4m compressor, gentle (it was part of Clean up
    /// until MN heard the voice pump with it, 2026-11-16).
    pub even_out: bool,
    /// Duck while I talk: the channels go quieter by `duck_db` while the
    /// mic is open, so less of the speakers reaches the mic and the echo
    /// canceller has less to take out (MN's HS7 monitors, 2026-11-16).
    pub duck: bool,
    /// How much quieter, dB (-3 to -30).
    pub duck_db: f64,
    /// 1 once the gate's old defaults (85 %, 300 ms) were moved to the
    /// new ones; missing in older settings, so 0 there.
    #[serde(default)]
    pub gate_v: u32,
    /// Gain before everything else, dB (0 to 30): the gate hears a voice
    /// better when it is not quiet. MN's UR22 gave a quiet mic once
    /// EasyEffects' auto gain was gone (2026-11-16).
    pub gain: f64,
    /// The mic's EQ: a preset's name (built in or own), or "" for `eq`.
    pub eq_preset: String,
    /// Own values when `eq_preset` is "": five bands (VOICE_BANDS), dB.
    pub eq: [f64; 5],
    /// WebRTC's own noise suppression in the echo canceller: sounded
    /// like "an aquarium" with music and voices playing (MN, 0.8.65).
    pub extra_ns: bool,
    /// WebRTC's automatic level (as EasyEffects' auto gain did).
    pub auto_level: bool,
    /// The level gate: the mic opens only above this level (dBFS, after
    /// the noise filter); -70 is off. Keeps the hiss and the speakers'
    /// rest out between words (MN, 0.8.66: Legcord showed a constant
    /// floor). Old settings get the default.
    pub min_level: f64,
}

impl Default for Mic {
    fn default() -> Self {
        Self { on: false, device: String::new(), channel: "FL".into(), echo: true, threshold: 60.0, grace: 500, voice: true, even_out: false, duck: false, duck_db: DUCK_DB, gate_v: 1, gain: MIC_GAIN, eq_preset: "Clear voice".into(), eq: [0.0; 5], extra_ns: false, auto_level: false, min_level: MIN_LEVEL }
    }
}

impl Mic {
    /// The gate's old defaults opened late and cut words (MN, 2026-11-16):
    /// moved once to the new ones; values chosen by hand stay.
    pub fn update_gate(&mut self) -> bool {
        if self.gate_v >= 1 {
            return false;
        }
        if self.threshold == 85.0 {
            self.threshold = 60.0;
        }
        if self.grace == 300 {
            self.grace = 500;
        }
        self.gate_v = 1;
        true
    }
}

/// The mic EQ's bands: name, filter, frequency (Hz), Q. Body, mud, nasal,
/// presence, air: where a voice is shaped.
pub const VOICE_BANDS: [(&str, &str, f64, f64); 5] = [
    ("m1", "bq_lowshelf", 120.0, 0.7),
    ("m2", "bq_peaking", 300.0, 1.0),
    ("m3", "bq_peaking", 1000.0, 1.0),
    ("m4", "bq_peaking", 4000.0, 1.0),
    ("m5", "bq_highshelf", 10000.0, 0.7),
];

/// Built-in mic presets (the five voice bands, dB). "Clear voice" is the
/// old fixed voice EQ (+3 dB presence) with a little less mud.
pub const VOICE_PRESETS: [(&str, [f64; 5]); 7] = [
    ("Flat", [0.0, 0.0, 0.0, 0.0, 0.0]),
    ("Clear voice", [0.0, -2.0, 0.0, 3.0, 1.0]),
    ("Radio", [5.0, -3.0, -1.0, 4.0, 3.0]),
    ("Podcast", [2.0, -2.0, 0.0, 2.0, 1.0]),
    ("Warm", [3.0, 1.0, -1.0, 0.0, -1.0]),
    ("Deep", [6.0, 2.0, -1.0, 1.0, 0.0]),
    ("Bright", [-2.0, -1.0, 0.0, 2.0, 4.0]),
];

/// A mic preset's values (own ones first), `None` if unknown.
pub fn voice_preset(own: &BTreeMap<String, [f64; 5]>, name: &str) -> Option<[f64; 5]> {
    own.get(name).copied().or_else(|| VOICE_PRESETS.iter().find(|(n, _)| *n == name).map(|(_, v)| *v))
}

pub fn clamp_voice(v: [f64; 5]) -> [f64; 5] {
    v.map(|x| if x.is_finite() { x.clamp(-12.0, 12.0) } else { 0.0 })
}

impl SoundSettings {
    /// The mic EQ's values (its preset's, or its own).
    pub fn mic_eq(&self) -> [f64; 5] {
        let m = &self.mic;
        clamp_voice(if m.eq_preset.is_empty() { m.eq } else { voice_preset(&self.mic_presets, &m.eq_preset).unwrap_or(m.eq) })
    }
}

/// The level gate's threshold to begin with and its range, dBFS.
pub const MIN_LEVEL: f64 = -50.0;
pub const MIN_LEVEL_OFF: f64 = -70.0;
const LEVEL_GATE: &str = "/usr/lib/ladspa/gate_1410.so";

/// Duck while I talk: how much quieter by default, and the bounds.
pub const DUCK_DB: f64 = -12.0;

pub fn duck_db(db: f64) -> f64 {
    if db.is_finite() { db.clamp(-30.0, -3.0) } else { DUCK_DB }
}

fn min_level(db: f64) -> f64 {
    if db.is_finite() { db.clamp(MIN_LEVEL_OFF, -10.0) } else { MIN_LEVEL }
}

/// The mic's gain to begin with, dB.
pub const MIC_GAIN: f64 = 12.0;
pub const MIC_GAIN_MAX: f64 = 30.0;
const LIMITER: &str = "/usr/lib/ladspa/fast_lookahead_limiter_1913.so";

/// rnnoise lets this much before the moment it hears a voice through, so
/// a word's first sound is not cut (it delays the mic by as much).
pub const GATE_LEAD_MS: u32 = 100;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct StreamMix {
    pub on: bool,
    /// game, chat, media, music, mic → in the stream mix and how loud.
    pub sources: BTreeMap<String, Send>,
}

impl Default for StreamMix {
    fn default() -> Self {
        let sources = ["game", "chat", "media", "music", "mic"]
            .iter()
            .map(|k| (k.to_string(), Send { on: *k != "music", volume: 100 }))
            .collect();
        Self { on: false, sources }
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Send {
    pub on: bool,
    pub volume: u32,
}

impl Default for Send {
    fn default() -> Self {
        Self { on: true, volume: 100 }
    }
}

impl SoundSettings {
    /// A channel's EQ values (its preset's, or its own).
    pub fn eq_of(&self, key: &str) -> [f64; 6] {
        let Some(ch) = self.channels.get(key) else { return [0.0; 6] };
        if ch.preset.is_empty() {
            return ch.eq;
        }
        preset(&self.presets, &ch.preset).unwrap_or(ch.eq)
    }
}

/// A preset by name: own ones first, then the built-in ones.
pub fn preset(own: &BTreeMap<String, [f64; 6]>, name: &str) -> Option<[f64; 6]> {
    own.get(name).copied().or_else(|| PRESETS.iter().find(|(n, _)| *n == name).map(|(_, v)| *v))
}

pub fn db_to_linear(db: f64) -> f64 {
    10f64.powf(db / 20.0)
}

/// Clamps EQ values to ±12 dB (pre-gain to −12..+6).
pub fn clamp_eq(v: [f64; 6]) -> [f64; 6] {
    let mut out = v;
    out[0] = v[0].clamp(-12.0, 6.0);
    for x in out.iter_mut().skip(1) {
        *x = x.clamp(-12.0, 12.0);
    }
    out
}

/// ChatMix (−100..100) → game and chat volume factors in percent.
pub fn chatmix(mix: i32) -> (u32, u32) {
    let m = mix.clamp(-100, 100);
    if m <= 0 {
        (100, (100 + m) as u32)
    } else {
        ((100 - m) as u32, 100)
    }
}

/// A volume in percent as PipeWire's linear factor (cubic, like pulse).
pub fn volume_factor(percent: u32) -> f64 {
    let p = f64::from(percent.min(150)) / 100.0;
    p * p * p
}

// ------------------------------------------------------- the PW config ----

/// What is installed (LADSPA plugins for the mic chain).
#[derive(Debug, Clone, Default)]
pub struct Installed {
    pub rnnoise: Option<PathBuf>,
    pub compressor: Option<PathBuf>,
    /// swh-plugins' look-ahead limiter (beside sc4m).
    pub limiter: Option<PathBuf>,
    /// swh-plugins' gate (the level gate).
    pub level_gate: Option<PathBuf>,
    /// rnnoise has the "Dry Mix" control (newer than 1.10).
    pub rnnoise_dry: bool,
}

impl Installed {
    pub fn look() -> Self {
        let found = |p: &str| Some(PathBuf::from(p)).filter(|p| p.exists());
        let rnnoise = found(RNNOISE);
        let rnnoise_dry = rnnoise.as_deref().is_some_and(has_dry_mix);
        Self { rnnoise, compressor: found(SC4M), limiter: found(LIMITER), level_gate: found(LEVEL_GATE), rnnoise_dry }
    }
}

/// Whether the rnnoise plugin names a "Dry Mix" port (its port names are
/// plain strings in the library). Read once per file version: the panel
/// asks often.
fn has_dry_mix(path: &std::path::Path) -> bool {
    use std::sync::Mutex;
    /// The file, its length and time, whether it has "Dry Mix".
    type Seen = (PathBuf, u64, Option<std::time::SystemTime>, bool);
    static SEEN: Mutex<Option<Seen>> = Mutex::new(None);
    let Ok(meta) = std::fs::metadata(path) else { return false };
    let (len, when) = (meta.len(), meta.modified().ok());
    let mut seen = SEEN.lock().unwrap_or_else(|e| e.into_inner());
    if let Some((p, l, w, dry)) = seen.as_ref() {
        if p == path && *l == len && *w == when {
            return *dry;
        }
    }
    let dry = std::fs::read(path).is_ok_and(|b| names_dry_mix(&b));
    *seen = Some((path.to_path_buf(), len, when, dry));
    dry
}

fn names_dry_mix(bytes: &[u8]) -> bool {
    bytes.windows(8).any(|w| w == b"Dry Mix\0")
}

/// A string for PipeWire's SPA-JSON (quoted, quotes and backslashes escaped).
fn sj(s: &str) -> String {
    let mut out = String::from("\"");
    for c in s.chars() {
        match c {
            '"' | '\\' => {
                out.push('\\');
                out.push(c);
            }
            c if c.is_control() => {}
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

/// Pro Audio devices name their channels AUX0, AUX1, …
fn is_pro(device: &str) -> bool {
    device.contains(".pro-input") || device.contains(".pro-output")
}

fn head(c: &mut String) {
    c.push_str("# Made by Game Companion (sound module) for its own `pipewire -c` child.\n");
    c.push_str("# Not read by the system's PipeWire; changes here are overwritten.\n");
    let _ = writeln!(c, "context.properties = {{ log.level = 2 core.daemon = false core.name = {} }}", sj(CLIENT));
    c.push_str("context.spa-libs = {\n  audio.convert.* = audioconvert/libspa-audioconvert\n  support.* = support/libspa-support\n}\n");
    c.push_str("context.modules = [\n");
    c.push_str("  { name = libpipewire-module-rt args = { nice.level = -11 } flags = [ ifexists nofail ] }\n");
    c.push_str("  { name = libpipewire-module-protocol-native }\n");
    c.push_str("  { name = libpipewire-module-client-node }\n");
    c.push_str("  { name = libpipewire-module-adapter }\n");
}

/// The front: what other programs pick (the mic `gc_mic`, the stream mix
/// `gc_stream`), in a child of its own that restarts only when one of
/// them comes or goes. "" when there is nothing to hold.
pub fn front_config(s: &SoundSettings) -> String {
    let mic = s.mic.on && !s.mic.device.is_empty();
    if !mic && !s.stream.on {
        return String::new();
    }
    let mut c = String::new();
    head(&mut c);
    if mic {
        // A copy: its input is linked by us (passive: the chain runs only
        // while someone records the mic).
        let _ = writeln!(
            c,
            "  {{ name = libpipewire-module-filter-chain\n    args = {{\n      node.description = {}\n      media.name = {}\n      filter.graph = {{ nodes = [ {{ type = builtin name = copy label = copy }} ] }}\n      audio.channels = 1\n      audio.rate = 48000\n      capture.props = {{ node.name = {} audio.position = [ MONO ] node.autoconnect = false node.passive = true }}\n      playback.props = {{ node.name = {} node.description = {} media.class = Audio/Source audio.position = [ MONO ] {LOW} }}\n    }}\n  }}",
            sj("Game Companion Mikro"),
            sj("Game Companion Mikro"),
            sj(MIC_FEED),
            sj(MIC),
            sj("Game Companion Mikro"),
        );
    }
    if s.stream.on {
        stream_mix(&mut c);
    }
    c.push_str("]\n");
    c
}

/// The chains' child's whole PipeWire config (channels, echo canceller,
/// mic chain, sends); restarted when it changes.
pub fn config(s: &SoundSettings, inst: &Installed) -> String {
    let mut c = String::new();
    head(&mut c);
    let echo = s.mic.on && s.mic.echo && !s.mic.device.is_empty();
    if echo {
        echo_cancel(&mut c, &s.mic);
    }
    for (key, node, desc) in CHANNELS {
        let clean = match &inst.rnnoise {
            Some(rn) if key == "chat" && s.voices.on => Some((rn.as_path(), s.voices.strength, inst.rnnoise_dry)),
            _ => None,
        };
        channel(&mut c, key, node, desc, &s.eq_of(key), clean);
    }
    if s.mic.on && !s.mic.device.is_empty() {
        mic_chain(&mut c, &s.mic, &s.mic_eq(), echo, inst);
    }
    if s.stream.on {
        for (key, node, desc) in CHANNELS {
            let send = s.stream.sources.get(key).cloned().unwrap_or_default();
            sendto(&mut c, key, node, desc, true, &send);
        }
        if s.mic.on && !s.mic.device.is_empty() {
            let send = s.stream.sources.get("mic").cloned().unwrap_or_default();
            sendto(&mut c, "mic", MIC, "Game Companion Mikro", false, &send);
        }
    }
    c.push_str("]\n");
    c
}

/// Low priority: a virtual sink must never become the default output
/// (its sound goes to the default output: a loop).
const LOW: &str = "priority.session = 0 priority.driver = 0";

/// The echo canceller's block (frames at 48 kHz) and the graph's quantum
/// while it runs. PipeWire's echo-cancel hands its source one block per
/// cycle: with WebRTC's 10 ms (480) blocks in a 2048 graph (MN's UR22,
/// min-quantum 1024) three quarters of the voice were lost and it sounded
/// broken (0.8.61). Four blocks (1920) and the graph held at 1920 while it
/// runs (`node.force-quantum`) fit exactly: no gaps on the bench.
pub const AEC_BLOCK: u32 = 1920;

fn echo_cancel(c: &mut String, mic: &Mic) {
    let capture_pos = if is_pro(&mic.device) { "[ AUX0 AUX1 ]" } else { "[ FL FR ]" };
    let _ = writeln!(
        c,
        "  {{ name = libpipewire-module-echo-cancel\n    args = {{\n      library.name = aec/libspa-aec-webrtc\n      monitor.mode = true\n      node.latency = \"{AEC_BLOCK}/48000\"\n      audio.channels = 2\n      audio.position = [ FL FR ]\n      aec.args = {{ webrtc.extended_filter = true webrtc.delay_agnostic = true webrtc.high_pass_filter = true webrtc.noise_suppression = {} webrtc.gain_control = {} }}\n      capture.props = {{ node.name = \"gc_aec.capture\" target.object = {} audio.position = {capture_pos} node.passive = true node.force-quantum = {AEC_BLOCK} }}\n      source.props = {{ node.name = \"gc_aec.source\" node.description = {} {LOW} }}\n      sink.props = {{ node.name = {} }}\n    }}\n  }}",
        mic.extra_ns,
        mic.auto_level,
        sj(&mic.device),
        sj("Game Companion Mikro (roh)"),
        sj(ECHO_REF),
    );
}

/// A channel's filter chain. `clean`: rnnoise in front (the CHAT
/// channel with Clean up the others' voices): plugin, strength, whether it
/// has "Dry Mix". The graph is mono and PipeWire runs a copy per side.
fn channel(c: &mut String, key: &str, node: &str, desc: &str, eq: &[f64; 6], clean: Option<(&std::path::Path, u32, bool)>) {
    let eq = clamp_eq(*eq);
    let _ = writeln!(c, "  {{ name = libpipewire-module-filter-chain\n    args = {{\n      node.description = {}\n      media.name = {}\n      filter.graph = {{\n        nodes = [", sj(desc), sj(desc));
    if let Some((rn, strength, dry_ok)) = clean {
        // copy → rnnoise → mix "In 1"; copy → mix "In 2" is the plain
        // voice, heard only during "Hear it" (never both at once: their
        // delays differ). Mix "Gain 1"/"Gain 2" are set live.
        let (dry, vad) = voices_values(strength, dry_ok);
        let dry_ctl = if dry_ok { format!(" \"Dry Mix\" = {dry:.3}") } else { String::new() };
        c.push_str("          { type = builtin name = cp label = copy }\n");
        let _ = writeln!(
            c,
            "          {{ type = ladspa name = rn plugin = {} label = noise_suppressor_mono control = {{ \"VAD Threshold (%)\" = {vad:.1} \"VAD Grace Period (ms)\" = {VOICES_GRACE_MS}{dry_ctl} }} }}",
            sj(&rn.display().to_string())
        );
        c.push_str("          { type = builtin name = mix label = mixer control = { \"Gain 1\" = 1.0 \"Gain 2\" = 0.0 } }\n");
    }
    let _ = writeln!(c, "          {{ type = builtin name = pre label = linear control = {{ \"Mult\" = {:.6} \"Add\" = 0.0 }} }}", db_to_linear(eq[0]));
    for (i, (name, label, freq, q)) in BANDS.iter().enumerate() {
        let _ = writeln!(c, "          {{ type = builtin name = {name} label = {label} control = {{ \"Freq\" = {freq:.1} \"Q\" = {q:.2} \"Gain\" = {:.2} }} }}", eq[i + 1]);
    }
    // Duck while I talk: 1 unless the mic is open (set live).
    c.push_str("          { type = builtin name = duck label = linear control = { \"Mult\" = 1.0 \"Add\" = 0.0 } }\n");
    c.push_str("        ]\n        links = [\n");
    if clean.is_some() {
        c.push_str("          { output = \"cp:Out\" input = \"rn:Input\" }\n");
        c.push_str("          { output = \"cp:Out\" input = \"mix:In 2\" }\n");
        c.push_str("          { output = \"rn:Output\" input = \"mix:In 1\" }\n");
        c.push_str("          { output = \"mix:Out\" input = \"pre:In\" }\n");
    }
    let names = ["pre", "b1", "b2", "b3", "b4", "b5", "duck"];
    for w in names.windows(2) {
        let _ = writeln!(c, "          {{ output = \"{}:Out\" input = \"{}:In\" }}", w[0], w[1]);
    }
    c.push_str("        ]\n");
    if clean.is_some() {
        // Named: the mixer's free inputs must not become the graph's.
        c.push_str("        inputs = [ \"cp:In\" ]\n        outputs = [ \"duck:Out\" ]\n");
    }
    c.push_str("      }\n      audio.channels = 2\n      audio.position = [ FL FR ]\n");
    let _ = writeln!(c, "      capture.props = {{ node.name = {} media.class = Audio/Sink {LOW} gc.channel = {} }}", sj(node), sj(key));
    let _ = writeln!(c, "      playback.props = {{ node.name = {} node.passive = true }}\n    }}\n  }}", sj(&format!("{node}.out")));
}

fn mic_chain(c: &mut String, mic: &Mic, eq: &[f64; 5], echo: bool, inst: &Installed) {
    // Nodes in order: the gain, rnnoise (noise and voice gate), the voice
    // EQ and the compressor, the limiter. The gain first: rnnoise's voice
    // likelihood stays low for a quiet voice and the gate opened late.
    let mut nodes: Vec<String> = Vec::new();
    let mut chain: Vec<(&str, &str, &str)> = Vec::new(); // name, in port, out port
    nodes.push(format!("          {{ type = builtin name = gain label = linear control = {{ \"Mult\" = {:.6} \"Add\" = 0.0 }} }}", db_to_linear(mic_gain(mic.gain))));
    chain.push(("gain", "In", "Out"));
    if let Some(rn) = &inst.rnnoise {
        nodes.push(format!(
            "          {{ type = ladspa name = rn plugin = {} label = noise_suppressor_mono control = {{ \"VAD Threshold (%)\" = {:.1} \"VAD Grace Period (ms)\" = {} \"Retroactive VAD Grace (ms)\" = {GATE_LEAD_MS} }} }}",
            sj(&rn.display().to_string()),
            mic.threshold.clamp(0.0, 99.0),
            mic.grace.min(2000)
        ));
        chain.push(("rn", "Input", "Output"));
    }
    if let Some(g) = &inst.level_gate {
        // After the noise filter: what is left between words (hiss, the
        // speakers' rest) is quiet, a voice at the mic is not. Quick to
        // open, holds 300 ms, closes over 150 ms.
        nodes.push(format!(
            "          {{ type = ladspa name = lvl plugin = {} label = gate control = {{ \"LF key filter (Hz)\" = 100.0 \"HF key filter (Hz)\" = 8000.0 \"Threshold (dB)\" = {:.1} \"Attack (ms)\" = 2.0 \"Hold (ms)\" = 300.0 \"Decay (ms)\" = 150.0 \"Range (dB)\" = -90.0 \"Output select (-1 = key listen, 0 = gate, 1 = bypass)\" = 0 }} }}",
            sj(&g.display().to_string()),
            min_level(mic.min_level)
        ));
        chain.push(("lvl", "Input", "Output"));
    }
    // The mic EQ: always there (flat costs nearly nothing), so a change
    // is live.
    for (i, (name, label, freq, q)) in VOICE_BANDS.iter().enumerate() {
        nodes.push(format!("          {{ type = builtin name = {name} label = {label} control = {{ \"Freq\" = {freq:.1} \"Q\" = {q:.2} \"Gain\" = {:.2} }} }}", eq[i]));
        chain.push((name, "In", "Out"));
    }
    // Clean up and Even out are always in the chain and switched live
    // (`gate_params`): a switch must not restart the chains.
    nodes.push(format!("          {{ type = builtin name = hp label = bq_highpass control = {{ \"Freq\" = {:.1} \"Q\" = 0.70 }} }}", hp_freq(mic.voice)));
    chain.push(("hp", "In", "Out"));
    if let Some(sc4) = &inst.compressor {
        // Gentle: RMS, 2:1 above -24 dB with a soft knee, slow to let go
        // (300 ms), so the voice does not pump (the old 3:1 with 150 ms
        // did, MN 2026-11-16). Off = 1:1 and no makeup.
        let (ratio, makeup) = comp_values(mic.even_out);
        nodes.push(format!(
            "          {{ type = ladspa name = comp plugin = {} label = sc4m control = {{ \"RMS/peak\" = 0.0 \"Attack time (ms)\" = 20.0 \"Release time (ms)\" = 300.0 \"Threshold level (dB)\" = -24.0 \"Ratio (1:n)\" = {ratio:.1} \"Knee radius (dB)\" = 8.0 \"Makeup gain (dB)\" = {makeup:.1} }} }}",
            sj(&sc4.display().to_string())
        ));
        chain.push(("comp", "Input", "Output"));
    }
    if let Some(lim) = &inst.limiter {
        // Never past -1 dBFS, however loud the gain makes it.
        nodes.push(format!(
            "          {{ type = ladspa name = lim plugin = {} label = fastLookaheadLimiter control = {{ \"Input gain (dB)\" = 0.0 \"Limit (dB)\" = -1.0 \"Release time (s)\" = 0.1 }} }}",
            sj(&lim.display().to_string())
        ));
        chain.push(("lim", "Input 1", "Output 1"));
    }
    let _ = writeln!(c, "  {{ name = libpipewire-module-filter-chain\n    args = {{\n      node.description = {}\n      media.name = {}\n      filter.graph = {{\n        nodes = [", sj("Game Companion Mikro"), sj("Game Companion Mikro"));
    for n in &nodes {
        c.push_str(n);
        c.push('\n');
    }
    c.push_str("        ]\n        links = [\n");
    for w in chain.windows(2) {
        let _ = writeln!(c, "          {{ output = \"{}:{}\" input = \"{}:{}\" }}", w[0].0, w[0].2, w[1].0, w[1].1);
        if w[1].0 == "lim" {
            // Its second input too: left open, the plugin read a null
            // buffer and the child crashed (bench).
            let _ = writeln!(c, "          {{ output = \"{}:{}\" input = \"lim:Input 2\" }}", w[0].0, w[0].2);
        }
    }
    // Named ends: the limiter is a stereo plugin, and its free second
    // output would make a mono chain two outputs wide (bench: "invalid
    // channels", the child did not start).
    let (first, last) = (chain[0], chain[chain.len() - 1]);
    let _ = writeln!(c, "        ]\n        inputs = [ \"{}:{}\" ]\n        outputs = [ \"{}:{}\" ]", first.0, first.1, last.0, last.2);
    c.push_str("      }\n      audio.channels = 1\n      audio.rate = 48000\n");
    let (source, pos) = if echo {
        ("gc_aec.source".to_string(), if mic.channel == "FR" || mic.channel == "AUX1" { "FR" } else { "FL" })
    } else {
        // Pro Audio devices call their inputs AUX0, AUX1.
        let pos = match (is_pro(&mic.device), mic.channel.as_str()) {
            (true, "FL") => "AUX0",
            (true, "FR") => "AUX1",
            (_, p) => p,
        };
        (mic.device.clone(), pos)
    };
    let pos = if ["FL", "FR", "AUX0", "AUX1", "MONO"].contains(&pos) { pos } else { "FL" };
    let _ = writeln!(c, "      capture.props = {{ node.name = \"gc_mic.in\" target.object = {} audio.position = [ {pos} ] stream.dont-remix = true node.passive = true }}", sj(&source));
    // Not a source of its own: a plain output, linked by us to the front.
    let _ = writeln!(c, "      playback.props = {{ node.name = {} audio.position = [ MONO ] node.autoconnect = false node.passive = true }}\n    }}\n  }}", sj(MIC_RAW));
}

/// The stream mix: a sink the sources play into and a source OBS records
/// (a client can't make a plain null sink, so a filter chain that copies).
fn stream_mix(c: &mut String) {
    let _ = writeln!(
        c,
        "  {{ name = libpipewire-module-filter-chain\n    args = {{\n      node.description = {}\n      media.name = {}\n      filter.graph = {{ nodes = [ {{ type = builtin name = copy label = copy }} ] }}\n      audio.channels = 2\n      audio.position = [ FL FR ]\n      capture.props = {{ node.name = {} node.description = {} media.class = Audio/Sink node.passive = true {LOW} }}\n      playback.props = {{ node.name = {} node.description = {} media.class = Audio/Source {LOW} }}\n    }}\n  }}",
        sj("Game Companion Stream"),
        sj("Game Companion Stream"),
        sj(STREAM_IN),
        sj("Game Companion Stream (Eingang)"),
        sj(STREAM),
        sj("Game Companion Stream"),
    );
}

/// One source into the stream mix: a loopback from a channel's monitor (or
/// the mic) to the stream mix, passive (idle until OBS records it).
fn sendto(c: &mut String, key: &str, node: &str, desc: &str, monitor: bool, send: &Send) {
    let factor = if send.on { volume_factor(send.volume) } else { 0.0 };
    let capture = if monitor { " stream.capture.sink = true" } else { "" };
    let (channels, pos) = if monitor { (2, "[ FL FR ]") } else { (1, "[ MONO ]") };
    let vols = if monitor { format!("{factor:.4} {factor:.4}") } else { format!("{factor:.4}") };
    let _ = writeln!(
        c,
        "  {{ name = libpipewire-module-loopback\n    args = {{\n      node.description = {}\n      audio.channels = {channels}\n      audio.position = {pos}\n      capture.props = {{ node.name = {} target.object = {}{capture} node.passive = true }}\n      playback.props = {{ node.name = {} target.object = {} node.passive = true channelmix.normalize = false channelVolumes = [ {vols} ] }}\n    }}\n  }}",
        sj(&format!("Stream: {desc}")),
        sj(&format!("gc_send_{key}")),
        sj(node),
        sj(&format!("gc_send_{key}.out")),
        sj(STREAM_IN),
    );
}

/// `pw-cli set-param` Props for a channel's EQ.
pub fn eq_params(eq: &[f64; 6]) -> String {
    let eq = clamp_eq(*eq);
    let mut p = format!("{{ params = [ \"pre:Mult\" {:.6}", db_to_linear(eq[0]));
    for (i, (name, _, _, _)) in BANDS.iter().enumerate() {
        let _ = write!(p, " \"{name}:Gain\" {:.2}", eq[i + 1]);
    }
    p.push_str(" ] }");
    p
}

/// `pw-cli set-param` Props for Clean up the others' voices: the strength,
/// or the plain voice while `raw` ("Hear it").
pub fn voices_params(strength: u32, dry_mix: bool, raw: bool) -> String {
    let (dry, vad) = voices_values(strength, dry_mix);
    let (wet, plain) = if raw { (0.0, 1.0) } else { (1.0, 0.0) };
    let mut p = format!("{{ params = [ \"rn:VAD Threshold (%)\" {vad:.1} \"mix:Gain 1\" {wet:.1} \"mix:Gain 2\" {plain:.1}");
    if dry_mix {
        let _ = write!(p, " \"rn:Dry Mix\" {dry:.3}");
    }
    p.push_str(" ] }");
    p
}

/// Clean up's high-pass: 80 Hz on, 5 Hz (nothing heard) off.
fn hp_freq(on: bool) -> f64 {
    if on { 80.0 } else { 5.0 }
}

/// Even out's ratio and makeup: on 2:1 +3 dB, off 1:1 (passes as it is).
fn comp_values(on: bool) -> (f64, f64) {
    if on { (2.0, 3.0) } else { (1.0, 0.0) }
}

/// `pw-cli set-param` Props for the mic chain's live values (gain, gate,
/// floor, EQ, Clean up, Even out when the compressor is there).
pub fn gate_params(mic: &Mic, eq: &[f64; 5], comp: bool) -> String {
    let mut p = format!(
        "{{ params = [ \"gain:Mult\" {:.6} \"rn:VAD Threshold (%)\" {:.1} \"rn:VAD Grace Period (ms)\" {:.1} \"lvl:Threshold (dB)\" {:.1}",
        db_to_linear(mic_gain(mic.gain)),
        mic.threshold.clamp(0.0, 99.0),
        f64::from(mic.grace.min(2000)),
        min_level(mic.min_level)
    );
    for (i, (name, _, _, _)) in VOICE_BANDS.iter().enumerate() {
        let _ = write!(p, " \"{name}:Gain\" {:.2}", clamp_voice(*eq)[i]);
    }
    let _ = write!(p, " \"hp:Freq\" {:.1}", hp_freq(mic.voice));
    if comp {
        let (ratio, makeup) = comp_values(mic.even_out);
        let _ = write!(p, " \"comp:Ratio (1:n)\" {ratio:.1} \"comp:Makeup gain (dB)\" {makeup:.1}");
    }
    p.push_str(" ] }");
    p
}

fn mic_gain(db: f64) -> f64 {
    if db.is_finite() { db.clamp(0.0, MIC_GAIN_MAX) } else { MIC_GAIN }
}

/// `pw-cli set-param` Props for a stream-mix source.
pub fn send_params(send: &Send, channels: usize) -> String {
    let f = if send.on { volume_factor(send.volume) } else { 0.0 };
    let vols = vec![format!("{f:.4}"); channels.max(1)].join(", ");
    format!("{{ channelVolumes = [ {vols} ] }}")
}

// ------------------------------------------------------------- streams ----

/// A playing stream, from `pactl -f json list sink-inputs`.
#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct App {
    pub index: u64,
    /// The sink's name it plays to now.
    pub sink: String,
    pub name: String,
    pub binary: String,
    pub pid: u32,
    pub node: String,
}

/// Streams from pactl's JSON (`sinks` maps the sink index to its name).
pub fn parse_apps(inputs: &str, sinks: &str) -> Vec<App> {
    parse_streams(inputs, sinks, "sink")
}

/// Recording streams (`pactl -f json list source-outputs`, `sources`);
/// `App::sink` holds the source they record from.
pub fn parse_recorders(outputs: &str, sources: &str) -> Vec<App> {
    parse_streams(outputs, sources, "source").into_iter().filter(|a| a.binary != "parec" && a.binary != "pw-record").collect()
}

/// Whether pactl's JSON list of sources holds `name`.
pub fn has_source(sources: &str, name: &str) -> bool {
    serde_json::from_str::<Vec<Value>>(sources).unwrap_or_default().iter().any(|s| s.get("name").and_then(Value::as_str) == Some(name))
}

/// Programs that record from our mic (`gc_mic`), once each.
pub fn mic_users(recorders: &[App]) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    for a in recorders.iter().filter(|a| a.sink == MIC) {
        let p = recorder_id(a);
        if !p.trim().is_empty() && !out.contains(&p) {
            out.push(p);
        }
    }
    out
}

/// Recording streams of `users` that record from somewhere else than our
/// mic: they fell back to another source while the front was down.
pub fn mic_strays(recorders: &[App], users: &[String]) -> Vec<u64> {
    recorders.iter().filter(|a| a.sink != MIC && users.iter().any(|u| *u == recorder_id(a))).map(|a| a.index).collect()
}

/// Who records, for the note: binary and client name together, as Arch's
/// Legcord runs on the system's `electron` (QA, 2026-12-12): the binary
/// alone would also pull back other Electron programs.
fn recorder_id(a: &App) -> String {
    format!("{}\t{}", a.binary, a.name)
}

fn parse_streams(inputs: &str, sinks: &str, key: &str) -> Vec<App> {
    let sinks: Vec<Value> = serde_json::from_str(sinks).unwrap_or_default();
    let names: BTreeMap<u64, String> = sinks
        .iter()
        .filter_map(|s| Some((s.get("index")?.as_u64()?, s.get("name")?.as_str()?.to_string())))
        .collect();
    let inputs: Vec<Value> = serde_json::from_str(inputs).unwrap_or_default();
    inputs
        .iter()
        .filter_map(|i| {
            let p = i.get("properties")?;
            let s = |k: &str| p.get(k).and_then(Value::as_str).unwrap_or("").to_string();
            let sink = i.get(key).and_then(Value::as_u64).and_then(|n| names.get(&n).cloned()).unwrap_or_default();
            Some(App {
                index: i.get("index")?.as_u64()?,
                sink,
                name: s("application.name"),
                binary: s("application.process.binary"),
                pid: s("application.process.id").parse().unwrap_or(0),
                node: s("node.name"),
            })
        })
        .filter(|a| !is_own(a))
        .collect()
}

/// The name shown for a stream: Game Companion's own say what they are.
pub fn label(app: &App) -> String {
    match app.name.as_str() {
        "game-companion-radio" => "Game Companion · Radio".into(),
        "Game Companion" => "Game Companion · Video".into(),
        _ => app.name.clone(),
    }
}

/// The program a stream belongs to: its binary, else its name.
pub fn program(app: &App) -> &str {
    if app.binary.is_empty() { &app.name } else { &app.binary }
}

/// One row of the APPS list: the streams of one program with the same
/// name on the same channel (Legcord opens several at once: MN, 0.9.x).
/// Order follows each row's first stream.
pub fn rows(list: &[(App, String)]) -> Vec<(App, String, Vec<u64>)> {
    let mut out: Vec<(App, String, Vec<u64>)> = Vec::new();
    for (a, key) in list {
        let same = |r: &&mut (App, String, Vec<u64>)| r.1 == *key && program(&r.0) == program(a) && label(&r.0) == label(a);
        if let Some(r) = out.iter_mut().find(|r| same(r)) {
            r.2.push(a.index);
        } else {
            out.push((a.clone(), key.clone(), vec![a.index]));
        }
    }
    out
}

/// Our own chains' streams and EasyEffects' are never moved.
fn is_own(a: &App) -> bool {
    a.node.starts_with("sonar_") || a.node.starts_with("gc_") || a.name == CLIENT || a.node.starts_with("ee_") || a.binary == "easyeffects"
}

/// The running game, as far as sound needs it.
#[derive(Debug, Clone, Default)]
pub struct GameAudio {
    /// Lower-case process names.
    pub processes: Vec<String>,
    pub steam_appid: Option<u32>,
}

/// Whether a process (or one of its parents) is the running game's.
pub fn is_game(pid: u32, game: &GameAudio, proc_root: &Path) -> bool {
    if pid == 0 || (game.processes.is_empty() && game.steam_appid.is_none()) {
        return false;
    }
    let mut pid = pid;
    for _ in 0..8 {
        let dir = proc_root.join(pid.to_string());
        let comm = std::fs::read_to_string(dir.join("comm")).unwrap_or_default().trim().to_lowercase();
        if !comm.is_empty() && game.processes.iter().any(|p| p == &comm || (comm.len() == 15 && p.starts_with(&comm))) {
            return true;
        }
        if let Some(id) = game.steam_appid {
            let env = std::fs::read(dir.join("environ")).unwrap_or_default();
            let want = [format!("SteamAppId={id}"), format!("STEAM_COMPAT_APP_ID={id}")];
            if env.split(|&b| b == 0).any(|e| want.iter().any(|w| e == w.as_bytes())) {
                return true;
            }
        }
        // The parent, from /proc/<pid>/stat (the field after the name).
        let stat = std::fs::read_to_string(dir.join("stat")).unwrap_or_default();
        let parent = stat.rsplit_once(')').and_then(|(_, rest)| rest.split_whitespace().nth(1)).and_then(|p| p.parse::<u32>().ok());
        match parent {
            Some(p) if p > 1 => pid = p,
            _ => return false,
        }
    }
    false
}

/// Which channel a stream belongs on: a fixed choice first, then the running
/// game, then known programs; everything else on media (with speakers every
/// stream must pass the echo reference).
pub fn channel_for(app: &App, routes: &BTreeMap<String, String>, game: &GameAudio, proc_root: &Path) -> &'static str {
    let key = |k: &str| CHANNELS.iter().find(|(c, _, _)| *c == k).map(|(c, _, _)| *c);
    for who in [&app.binary, &app.name] {
        if who.is_empty() {
            continue;
        }
        if let Some(k) = routes.get(who.as_str()).and_then(|k| key(k)) {
            return k;
        }
    }
    if is_game(app.pid, game, proc_root) {
        return "game";
    }
    let b = app.binary.to_lowercase();
    let n = app.name.to_lowercase();
    if b.contains("legcord") || n.contains("legcord") || b == "discord" || n == "discord" || b.contains("vesktop") {
        return "chat";
    }
    // Game Companion's own radio (its mpv names itself so).
    if n.contains("game-companion-radio") {
        return "music";
    }
    if ["spotify", "strawberry", "elisa", "audacious", "rhythmbox", "lollypop", "amarok", "clementine", "deadbeef", "cmus", "mpd", "tidal-hifi", "feishin"].iter().any(|m| b == *m || n == *m) {
        return "music";
    }
    "media"
}

/// One of the running game's streams, as the sound log follows it (MN,
/// 2026-12-29: Path of Exile 2 stops, picture and sound, when many sounds
/// come together, and nothing showed what its sound did in that second).
#[derive(Debug, Clone, PartialEq)]
pub struct GameStream {
    pub index: u64,
    /// The program, as `program` names it.
    pub who: String,
    /// The sink it plays to.
    pub sink: String,
    /// Paused by the program itself.
    pub corked: bool,
    /// The buffer it asks for: PipeWire's `node.latency` ("480/48000").
    pub latency: String,
}

/// `node.latency` in plain words: "480/48000 (10 ms)"; as it is when it
/// cannot be read, "not told" when the stream has none.
pub fn latency_words(latency: &str) -> String {
    let ms = latency.split_once('/').and_then(|(n, d)| Some((n.trim().parse::<f64>().ok()?, d.trim().parse::<f64>().ok()?))).filter(|(_, d)| *d > 0.0).map(|(n, d)| n * 1000.0 / d);
    match ms {
        Some(ms) => format!("{latency} ({ms:.0} ms)"),
        None if latency.is_empty() => "not told".into(),
        None => latency.to_string(),
    }
}

/// The process ids pactl's JSON list of clients tells for one client:
/// the one PipeWire took from the socket (`pipewire.sec.pid`) and the one
/// the program told itself.
fn client_pids(clients: &[Value], client: &str) -> Vec<u32> {
    let Some(p) = clients.iter().find(|c| c.get("index").and_then(Value::as_u64).map(|i| i.to_string()).as_deref() == Some(client)).and_then(|c| c.get("properties")) else { return Vec::new() };
    ["pipewire.sec.pid", "application.process.id"].iter().filter_map(|k| p.get(*k).and_then(Value::as_str)?.parse().ok()).collect()
}

/// The running game's streams, from pactl's JSON lists. A stream made
/// through PipeWire's own library (Proton's PipeWire sound driver: Path of
/// Exile 2, MN, 2026-12-29) carries no process id itself, only its
/// client does (`clients`: `pactl -f json list clients`); such a stream
/// also counts when it is named like one of the game's processes.
pub fn game_streams(inputs: &str, sinks: &str, clients: &str, game: &GameAudio, proc_root: &Path) -> Vec<GameStream> {
    let raw: Vec<Value> = serde_json::from_str(inputs).unwrap_or_default();
    let clients: Vec<Value> = serde_json::from_str(clients).unwrap_or_default();
    let find = |index: u64| raw.iter().find(|i| i.get("index").and_then(Value::as_u64) == Some(index));
    let ours = |a: &App| {
        if is_game(a.pid, game, proc_root) {
            return true;
        }
        let client = find(a.index).and_then(|i| i.get("client")).map(|c| c.as_str().map(str::to_string).unwrap_or_else(|| c.to_string())).unwrap_or_default();
        if client_pids(&clients, &client).into_iter().any(|pid| is_game(pid, game, proc_root)) {
            return true;
        }
        a.pid == 0 && [&a.name, &a.node, &a.binary].iter().any(|n| !n.is_empty() && game.processes.iter().any(|p| *p == n.to_lowercase()))
    };
    parse_apps(inputs, sinks)
        .into_iter()
        .filter(ours)
        .map(|a| {
            let i = find(a.index);
            let corked = i.and_then(|i| i.get("corked")).and_then(Value::as_bool).unwrap_or(false);
            let latency = i.and_then(|i| i.pointer("/properties/node.latency")).and_then(Value::as_str).unwrap_or("").to_string();
            GameStream { index: a.index, who: program(&a).to_string(), sink: a.sink, corked, latency }
        })
        .collect()
}

/// A stream's sink for the log: a new stream has none for a moment.
fn sink_words(sink: &str) -> &str {
    if sink.is_empty() { "no device yet" } else { sink }
}

/// What happened to the game's streams between two looks, one line each
/// for the sound log; nothing when nothing changed.
pub fn stream_changes(before: &[GameStream], now: &[GameStream]) -> Vec<String> {
    let mut out = Vec::new();
    for b in before {
        match now.iter().find(|n| n.index == b.index) {
            None => out.push(format!("game stream {} ({}) ended", b.index, b.who)),
            Some(n) => {
                if n.corked != b.corked {
                    out.push(format!("game stream {} ({}) {}", n.index, n.who, if n.corked { "paused by the game" } else { "plays again" }));
                }
                if n.sink != b.sink {
                    out.push(format!("game stream {} ({}) now plays to {} (was {})", n.index, n.who, sink_words(&n.sink), sink_words(&b.sink)));
                }
                if n.latency != b.latency {
                    out.push(format!("game stream {} ({}) now asks for a buffer of {}", n.index, n.who, latency_words(&n.latency)));
                }
            }
        }
    }
    for n in now.iter().filter(|n| before.iter().all(|b| b.index != n.index)) {
        out.push(format!("game stream {} ({}) started on {}, asks for a buffer of {}{}", n.index, n.who, sink_words(&n.sink), latency_words(&n.latency), if n.corked { ", paused" } else { "" }));
    }
    out
}

/// How a line of `pactl subscribe` concerns the playing streams: 'n' a new
/// one, 'c' one changed or ended.
pub fn stream_event(line: &str) -> Option<char> {
    if !line.contains("on sink-input") {
        None
    } else if line.contains("'new'") {
        Some('n')
    } else if line.contains("'remove'") || line.contains("'change'") {
        Some('c')
    } else {
        None
    }
}

/// The least time between two looks at the game's streams.
const GAME_LOOK_MS: u64 = 200;

/// The moves that put every stream on its channel: (stream index, sink).
pub fn moves(apps: &[App], s: &SoundSettings, game: &GameAudio, proc_root: &Path) -> Vec<(u64, &'static str)> {
    apps.iter()
        .filter_map(|a| {
            let k = channel_for(a, &s.routes, game, proc_root);
            let sink = CHANNELS.iter().find(|(c, _, _)| *c == k).map(|(_, n, _)| *n)?;
            (a.sink != sink).then_some((a.index, sink))
        })
        .collect()
}

/// pw-dump's array (it may print more after it while things change).
fn first_json(dump: &str) -> Vec<Value> {
    serde_json::Deserializer::from_str(dump).into_iter::<Vec<Value>>().next().and_then(Result::ok).unwrap_or_default()
}

/// Node ids by name, from `pw-dump`.
pub fn node_ids(dump: &str) -> BTreeMap<String, u64> {
    let all = first_json(dump);
    all.iter()
        .filter(|o| o.get("type").and_then(Value::as_str) == Some("PipeWire:Interface:Node"))
        .filter_map(|o| Some((o.pointer("/info/props/node.name")?.as_str()?.to_string(), o.get("id")?.as_u64()?)))
        .collect()
}

/// Hardware microphones from `pw-dump`: (node name, description).
pub fn microphones(dump: &str) -> Vec<(String, String)> {
    let all = first_json(dump);
    all.iter()
        .filter(|o| o.get("type").and_then(Value::as_str) == Some("PipeWire:Interface:Node"))
        .filter_map(|o| {
            let p = o.pointer("/info/props")?;
            (p.get("media.class")?.as_str()? == "Audio/Source" && p.get("device.id").is_some()).then(|| {
                let name = p.get("node.name").and_then(Value::as_str).unwrap_or("").to_string();
                let desc = p.get("node.description").and_then(Value::as_str).unwrap_or(&name).to_string();
                (name, desc)
            })
        })
        .filter(|(n, _)| !n.is_empty())
        .collect()
}

/// Whether EasyEffects runs (it grabs every stream and adds its filters:
/// the cause of MN's dropouts).
pub fn easyeffects_running(proc_root: &Path) -> bool {
    std::fs::read_dir(proc_root)
        .into_iter()
        .flatten()
        .flatten()
        .any(|e| std::fs::read_to_string(e.path().join("comm")).is_ok_and(|c| c.trim() == "easyeffects"))
}

// ------------------------------------------------------- Sonar light ----

/// Takes over Sonar light's choices once (~/.config/sonar): own presets,
/// each channel's preset, fixed routes. Aux becomes music.
pub fn take_sonar(dir: &Path, s: &mut SoundSettings) -> bool {
    if !dir.is_dir() {
        return false;
    }
    if let Ok(entries) = std::fs::read_dir(dir.join("presets")) {
        for e in entries.flatten() {
            let path = e.path();
            let Some(name) = path.file_stem().and_then(|n| n.to_str()).map(str::to_string) else { continue };
            if path.extension().and_then(|x| x.to_str()) != Some("preset") || PRESETS.iter().any(|(n, _)| *n == name) {
                continue;
            }
            let text = std::fs::read_to_string(&path).unwrap_or_default();
            let line = text.lines().find(|l| !l.trim().is_empty() && !l.trim_start().starts_with('#')).unwrap_or("");
            let nums: Vec<f64> = line.split_whitespace().filter_map(|n| n.parse().ok()).collect();
            if let Ok(v) = <[f64; 6]>::try_from(nums) {
                s.presets.insert(name, clamp_eq(v));
            }
        }
    }
    let map = |k: &str| if k == "aux" { "music".to_string() } else { k.to_string() };
    for line in std::fs::read_to_string(dir.join("state")).unwrap_or_default().lines() {
        let mut w = line.split_whitespace();
        if let (Some(ch), Some(p)) = (w.next(), w.next()) {
            if let Some(c) = s.channels.get_mut(&map(ch)) {
                if preset(&s.presets, p).is_some() {
                    c.preset = p.to_string();
                }
            }
        }
    }
    for line in std::fs::read_to_string(dir.join("routes")).unwrap_or_default().lines() {
        let mut w = line.split_whitespace();
        if let (Some(prog), Some(ch)) = (w.next(), w.next()) {
            let ch = map(ch);
            if CHANNELS.iter().any(|(c, _, _)| *c == ch) {
                s.routes.insert(prog.to_string(), ch);
            }
        }
    }
    true
}

// ------------------------------------------------------------ runtime ----

/// Asks for the worker thread.
#[derive(Debug, Clone)]
pub enum Cmd {
    /// New settings: the child starts, restarts (config changed) or stops.
    Apply(Box<SoundSettings>),
    /// A channel's EQ, live (no restart).
    Eq(String, [f64; 6]),
    /// Channel volumes and ChatMix, live.
    Volumes(Box<SoundSettings>),
    /// The voice gate, live.
    Gate(Box<Mic>, [f64; 5]),
    /// A stream-mix source, live: key, send.
    Send(String, Send),
    /// The running game changed.
    Game(GameAudio),
    /// Move one stream now (index, channel key).
    Move(u64, String),
    /// Look at the streams again (and move them).
    Refresh,
    /// After a click moved streams: put back any the session manager
    /// moved back (WirePlumber does that now and then when several streams
    /// of one program move at once; QA, 2026-12-12). The number counts the
    /// looks after one click.
    Recheck(u8),
    /// After the front (re)started: put the programs that recorded our mic
    /// before back on it (Legcord stayed on the fallback mic after every
    /// update; MN, 2026-12-12). The number counts the looks.
    MicBack(u8),
    /// A recording stream came, went or moved: note who records our mic.
    MicNote,
    /// A playing stream came, went or changed: log what the running game's
    /// streams did (only while a game runs).
    GameSound,
    /// The mic's level meter on or off (only while something shows it).
    Meter(bool),
    /// From the meter's reader: level 0 to 100, voice passes the gate.
    Level(u8, bool),
    /// Record the mic 10 s and play it back.
    Hear,
    /// From the hear test: "recording", "playing" or "" (done).
    Hearing(String),
    /// Ask EasyEffects to quit (the person's click).
    CloseEasyEffects,
    /// The channels' level meters on or off (only while the MIXER shows).
    ChannelMeters(bool),
    /// From a channel meter's reader: channel index, level 0 to 100.
    ChannelLevel(u8, u8),
    /// Write a snapshot of the graph into the sound log ("Copy sound log").
    Report,
    /// Duck while I talk: on, how much (dB), live.
    DuckPrefs(bool, f64),
    /// Clean up the others' voices: strength, and the plain voice ("Hear
    /// it"), live.
    Voices(u32, bool),
    /// From the ducker: the channels' duck now, dB (0 = not ducked).
    Duck(f64),
    /// From the snapshot's thread: done.
    Reported,
}

/// What the worker tells the Qt side.
#[derive(Debug, Clone)]
pub enum Event {
    /// The child runs (true) or not, and why not.
    Running(bool, String),
    /// The streams and the channel each is on.
    Apps(Vec<(App, String)>),
    /// Hardware microphones (node name, description).
    Mics(Vec<(String, String)>),
    /// EasyEffects runs.
    EasyEffects(bool),
    /// The mic after its chain: level 0 to 100, voice passes the gate.
    Level(u8, bool),
    /// The hear test: "recording", "playing" or "".
    Hearing(String),
    /// A snapshot is being written (true) or done (false).
    Reporting(bool),
    /// A channel's level (index in CHANNELS, 0 to 100).
    ChannelLevel(u8, u8),
}

/// Starts the worker thread (once, from the Qt thread; the children it
/// starts end with the app: PR_SET_PDEATHSIG follows this long-lived thread).
pub fn start(tell: impl Fn(Event) + std::marker::Send + 'static) -> Option<std::sync::mpsc::Sender<Cmd>> {
    let (tx, rx) = std::sync::mpsc::channel::<Cmd>();
    let watcher_tx = tx.clone();
    std::thread::Builder::new()
        .name("sound".into())
        .spawn(move || Worker::new(tell, watcher_tx).run(rx))
        .ok()?;
    Some(tx)
}

struct Worker<F: Fn(Event)> {
    tell: F,
    me: std::sync::mpsc::Sender<Cmd>,
    settings: SoundSettings,
    game: GameAudio,
    child: Option<std::process::Child>,
    watcher: Option<std::process::Child>,
    running_conf: String,
    ids: BTreeMap<String, u64>,
    proc_root: PathBuf,
    /// Streams put on a channel by hand (index → channel): left there.
    pinned: BTreeMap<u64, String>,
    /// The meter's `parec` (only while wanted and the chains run).
    meter: Option<std::process::Child>,
    meter_wanted: bool,
    hearing: bool,
    /// The channels' meters (`parec` of each channel's monitor).
    channel_meters: Vec<std::process::Child>,
    channel_meters_wanted: bool,
    /// Duck while I talk: `parec` of the finished mic, and the duck set now.
    ducker: Option<std::process::Child>,
    ducked: f64,
    /// The running game's streams at the last look, for the sound log.
    game_streams: Vec<GameStream>,
    /// When that look was, and whether one more is already asked for.
    game_looked: Option<std::time::Instant>,
    game_look_waits: bool,
    /// The front's child (gc_mic, gc_stream) and its config.
    front: Option<std::process::Child>,
    front_conf: String,
    /// `mic_back` still puts programs back after a front started.
    mic_back_busy: bool,
}

fn tool(name: &str) -> std::process::Command {
    let mut c = std::process::Command::new(name);
    // Plain numbers (pw-cli printed "0,56" in a German locale: read as NaN).
    c.env("LC_ALL", "C");
    c.stdin(std::process::Stdio::null()).stderr(std::process::Stdio::null());
    c
}

fn output(name: &str, args: &[&str]) -> Option<String> {
    let out = tool(name).args(args).output().ok()?;
    out.status.success().then(|| String::from_utf8_lossy(&out.stdout).into_owned())
}

fn quiet(name: &str, args: &[&str]) -> bool {
    tool(name).args(args).stdout(std::process::Stdio::null()).status().is_ok_and(|s| s.success())
}

/// The child's config file: in the runtime dir, never in ~/.config.
fn conf_path(name: &str) -> Option<PathBuf> {
    let dir = std::env::var_os("XDG_RUNTIME_DIR").map(PathBuf::from).filter(|p| p.is_absolute())?;
    Some(dir.join(name))
}

fn ours(node: &str) -> bool {
    node.starts_with("sonar_") || node.starts_with("gc_")
}

impl<F: Fn(Event)> Worker<F> {
    fn new(tell: F, me: std::sync::mpsc::Sender<Cmd>) -> Self {
        Self { tell, me, settings: SoundSettings::default(), game: GameAudio::default(), child: None, watcher: None, running_conf: String::new(), ids: BTreeMap::new(), proc_root: PathBuf::from("/proc"), pinned: BTreeMap::new(), meter: None, meter_wanted: false, hearing: false, channel_meters: Vec::new(), channel_meters_wanted: false, ducker: None, ducked: 0.0, game_streams: Vec::new(), game_looked: None, game_look_waits: false, front: None, front_conf: String::new(), mic_back_busy: false }
    }

    fn run(mut self, rx: std::sync::mpsc::Receiver<Cmd>) {
        while let Ok(cmd) = rx.recv() {
            // Rapid changes (a slider): only the newest of a kind counts.
            let mut cmds = vec![cmd];
            while let Ok(more) = rx.try_recv() {
                cmds.push(more);
            }
            let mut refresh = false;
            let mut moved = false;
            for (i, cmd) in cmds.iter().enumerate() {
                let later_same = cmds[i + 1..].iter().any(|c| std::mem::discriminant(c) == std::mem::discriminant(cmd) && same_target(c, cmd));
                if later_same {
                    continue;
                }
                match cmd {
                    Cmd::Apply(s) => self.apply(s),
                    Cmd::Eq(key, eq) => self.eq(key, eq),
                    Cmd::Volumes(s) => {
                        self.settings.channels = s.channels.clone();
                        self.settings.chatmix = s.chatmix;
                        self.volumes();
                    }
                    Cmd::Gate(mic, eq) => {
                        let comp = Installed::look().compressor.is_some();
                        self.settings.mic.voice = mic.voice;
                        self.settings.mic.even_out = mic.even_out;
                        self.set_props(MIC_RAW, &gate_params(mic, eq, comp));
                    }
                    Cmd::Voices(strength, raw) => {
                        self.settings.voices.strength = *strength;
                        if self.settings.voices.on {
                            let dry = Installed::look().rnnoise_dry;
                            self.set_props("sonar_chat", &voices_params(*strength, dry, *raw));
                        }
                    }
                    Cmd::Send(key, send) => {
                        let channels = if key == "mic" { 1 } else { 2 };
                        self.set_props(&format!("gc_send_{key}.out"), &send_params(send, channels));
                    }
                    Cmd::Game(g) => {
                        self.game = g.clone();
                        refresh = true;
                        // The log follows the new game's streams from here.
                        let _ = self.me.send(Cmd::GameSound);
                    }
                    Cmd::Move(index, key) => {
                        if let Some((_, node, _)) = CHANNELS.iter().find(|(k, _, _)| k == key) {
                            quiet("pactl", &["move-sink-input", &index.to_string(), node]);
                            self.pinned.insert(*index, key.clone());
                        }
                        refresh = true;
                        moved = true;
                    }
                    Cmd::Refresh => refresh = true,
                    Cmd::MicBack(n) => self.mic_back(*n),
                    Cmd::MicNote => self.note_mic_users(),
                    Cmd::GameSound => self.game_sound(),
                    Cmd::Recheck(n) => {
                        self.recheck();
                        if *n < RECHECKS {
                            self.later(*n + 1);
                        }
                        refresh = true;
                    }
                    Cmd::Meter(on) => {
                        self.meter_wanted = *on;
                        self.meter();
                    }
                    Cmd::Level(level, voice) => (self.tell)(Event::Level(*level, *voice)),
                    Cmd::Hear => self.hear(),
                    Cmd::Hearing(stage) => {
                        self.hearing = !stage.is_empty();
                        (self.tell)(Event::Hearing(stage.clone()));
                    }
                    Cmd::ChannelMeters(on) => {
                        self.channel_meters_wanted = *on;
                        self.channel_meters();
                    }
                    Cmd::ChannelLevel(i, level) => (self.tell)(Event::ChannelLevel(*i, *level)),
                    Cmd::Report => self.report(0),
                    Cmd::DuckPrefs(on, db) => {
                        let changed = self.settings.mic.duck != *on || self.settings.mic.duck_db != *db;
                        self.settings.mic.duck = *on;
                        self.settings.mic.duck_db = *db;
                        if changed {
                            crate::log::sound(&format!("duck while talking: {} ({:.0} dB)", if *on { "on" } else { "off" }, duck_db(*db)));
                            self.stop_ducker();
                            self.ducker();
                        }
                    }
                    Cmd::Duck(db) => self.duck(*db),
                    Cmd::Reported => (self.tell)(Event::Reporting(false)),
                    Cmd::CloseEasyEffects => {
                        quiet("easyeffects", &["--quit"]);
                        std::thread::sleep(std::time::Duration::from_millis(600));
                        (self.tell)(Event::EasyEffects(easyeffects_running(&self.proc_root)));
                    }
                }
            }
            if refresh {
                self.streams(true);
            }
            if moved {
                self.later(1);
            }
        }
        self.stop();
    }

    /// Asks for `Recheck(n)` a little later, on a short-lived thread (no
    /// timer runs while nothing was moved).
    fn later(&self, n: u8) {
        let wait = RECHECK_MS[usize::from(n.saturating_sub(1)).min(RECHECK_MS.len() - 1)];
        self.send_later(wait, Cmd::Recheck(n));
    }

    /// Sends `cmd` to the worker after `ms`, from a short-lived thread.
    fn send_later(&self, ms: u64, cmd: Cmd) {
        let me = self.me.clone();
        std::thread::Builder::new()
            .name("sound-later".into())
            .spawn(move || {
                std::thread::sleep(std::time::Duration::from_millis(ms));
                let _ = me.send(cmd);
            })
            .ok();
    }

    /// Notes in the sound log what the running game's streams did since
    /// the last look: started (with the buffer asked for), ended, paused,
    /// playing again, on another sink. Asked for by `pactl subscribe`'s
    /// events only, never by a timer, at most every `GAME_LOOK_MS`, and
    /// only while a game runs or its streams are still known.
    fn game_sound(&mut self) {
        let game_runs = !self.game.processes.is_empty() || self.game.steam_appid.is_some();
        if self.child.is_none() || (!game_runs && self.game_streams.is_empty()) {
            self.game_streams.clear();
            return;
        }
        let wait = std::time::Duration::from_millis(GAME_LOOK_MS);
        if let Some(left) = self.game_looked.and_then(|t| wait.checked_sub(t.elapsed())).filter(|l| !l.is_zero()) {
            if !self.game_look_waits {
                self.game_look_waits = true;
                self.send_later(left.as_millis() as u64 + 1, Cmd::GameSound);
            }
            return;
        }
        self.game_look_waits = false;
        self.game_looked = Some(std::time::Instant::now());
        let (Some(inputs), Some(sinks)) = (output("pactl", &["-f", "json", "list", "sink-inputs"]), output("pactl", &["-f", "json", "list", "sinks"])) else { return };
        let clients = output("pactl", &["-f", "json", "list", "clients"]).unwrap_or_default();
        let now = game_streams(&inputs, &sinks, &clients, &self.game, &self.proc_root);
        for line in stream_changes(&self.game_streams, &now) {
            crate::log::sound(&line);
        }
        self.game_streams = now;
    }

    /// The recording streams now, and whether our mic exists.
    fn recorders() -> Option<(Vec<App>, bool)> {
        let outputs = output("pactl", &["-f", "json", "list", "source-outputs"])?;
        let sources = output("pactl", &["-f", "json", "list", "sources"])?;
        Some((parse_recorders(&outputs, &sources), has_source(&sources, MIC)))
    }

    /// Keeps the note of programs recording our mic current (runtime dir),
    /// so the next front can put them back: after an update, a restart or
    /// a crash of the app, whose children end without `stop` (QA on 0.8.101).
    /// Written whenever a recording stream changes while our mic exists;
    /// never while it is gone (the streams fall back then) nor while
    /// `mic_back` still works on the old note. A program moved to another
    /// mic on purpose drops out of the note.
    fn note_mic_users(&mut self) {
        let Some(path) = conf_path(MIC_USERS) else { return };
        if self.front.is_none() || self.mic_back_busy {
            return;
        }
        let Some((rec, present)) = Self::recorders() else { return };
        if !present {
            return;
        }
        let users = mic_users(&rec);
        let old = std::fs::read_to_string(&path).unwrap_or_default();
        let text = users.join("\n");
        if old == text {
            return;
        }
        crate::log::sound(&format!("recording our mic: {}", if users.is_empty() { "nobody" } else { &text }.replace('\n', ", ").replace('\t', " / ")));
        if users.is_empty() {
            let _ = std::fs::remove_file(path);
        } else {
            let _ = std::fs::write(path, text);
        }
    }

    /// Moves the recording streams of the programs in the note back onto
    /// our mic. Looks a few times (a program may open its stream again a
    /// moment later), then keeps the note current again.
    fn mic_back(&mut self, n: u8) {
        let last = usize::from(n) >= MIC_BACK_MS.len();
        let users: Vec<String> = conf_path(MIC_USERS)
            .and_then(|p| std::fs::read_to_string(p).ok())
            .map(|t| t.lines().filter(|l| !l.trim().is_empty()).map(str::to_string).collect())
            .unwrap_or_default();
        if users.is_empty() || self.front.is_none() || !self.settings.mic.on {
            self.mic_back_busy = false;
            return;
        }
        for index in Self::recorders().map(|(r, _)| mic_strays(&r, &users)).unwrap_or_default() {
            let ok = quiet("pactl", &["move-source-output", &index.to_string(), MIC]);
            crate::log::sound(&format!("recording {index} back on {MIC}{}", if ok { "" } else { " FAILED" }));
        }
        if last {
            self.mic_back_busy = false;
            self.note_mic_users();
        } else {
            self.send_later(MIC_BACK_MS[usize::from(n)], Cmd::MicBack(n + 1));
        }
    }

    /// Moves streams a click put on a channel back there if something moved
    /// them away again.
    fn recheck(&mut self) {
        let (Some(inputs), Some(sinks)) = (output("pactl", &["-f", "json", "list", "sink-inputs"]), output("pactl", &["-f", "json", "list", "sinks"])) else { return };
        let apps = parse_apps(&inputs, &sinks);
        for (index, node) in strays(&apps, &self.pinned) {
            let ok = quiet("pactl", &["move-sink-input", &index.to_string(), node]);
            crate::log::sound(&format!("stream {index} was moved back → {node} again{}", if ok { "" } else { " FAILED" }));
        }
    }

    fn apply(&mut self, s: &SoundSettings) {
        self.settings = s.clone();
        (self.tell)(Event::EasyEffects(easyeffects_running(&self.proc_root)));
        if let Some(dump) = output("pw-dump", &[]) {
            (self.tell)(Event::Mics(microphones(&dump)));
        }
        if !s.on {
            self.stop();
            (self.tell)(Event::Running(false, String::new()));
            return;
        }
        let inst = Installed::look();
        let conf = config(s, &inst);
        let front_new = self.front_up(&front_config(s));
        let alive = self.child.as_mut().is_some_and(|c| matches!(c.try_wait(), Ok(None)));
        if alive && conf == self.running_conf {
            if front_new {
                self.link_mic();
            }
            self.volumes();
            self.streams(true);
            self.ducker();
            return;
        }
        self.stop_child();
        crate::log::sound(&format!(
            "== start: mic {} (device {}, input {}, echo {} (extra ns {}, auto level {}), gain {:+.0} dB, floor {:.0} dBFS, eq {:?} {:?}, gate {:.0} % / {} ms, clean up {}, even out {}, duck {} ({:.0} dB)), stream mix {}, chatmix {}, rnnoise {}, compressor {}, limiter {}",
            s.mic.on,
            if s.mic.device.is_empty() { "-" } else { &s.mic.device },
            s.mic.channel,
            s.mic.echo,
            s.mic.extra_ns,
            s.mic.auto_level,
            s.mic.gain,
            s.mic.min_level,
            s.mic.eq_preset,
            s.mic_eq(),
            s.mic.threshold,
            s.mic.grace,
            s.mic.voice,
            s.mic.even_out,
            s.mic.duck,
            duck_db(s.mic.duck_db),
            s.stream.on,
            s.chatmix,
            inst.rnnoise.is_some(),
            inst.compressor.is_some(),
            inst.limiter.is_some()
        ));
        for (key, _, _) in CHANNELS {
            let ch = s.channels.get(key).cloned().unwrap_or_default();
            crate::log::sound(&format!("channel {key}: preset {:?} eq {:?} volume {}", ch.preset, s.eq_of(key), ch.volume));
        }
        crate::log::sound(&format!("clean up the others' voices: {} (strength {} %, rnnoise dry mix {})", s.voices.on, s.voices.strength.min(100), inst.rnnoise_dry));
        crate::log::sound(&format!("== config\n{conf}== end of config"));
        match self.spawn(&conf) {
            Ok(()) => {
                crate::log::sound("chains running");
                self.link_mic();
                self.report(8);
                self.running_conf = conf;
                (self.tell)(Event::Running(true, String::new()));
                self.volumes();
                self.watch();
                self.streams(true);
                self.meter();
                self.channel_meters();
                self.ducker();
            }
            Err(why) => {
                crate::log::write("sound", &format!("chains did not start: {why}"));
                crate::log::sound(&format!("chains did not start: {why}"));
                (self.tell)(Event::Running(false, why));
            }
        }
    }

    fn spawn(&mut self, conf: &str) -> Result<(), String> {
        let names: Vec<&str> = CHANNELS.iter().map(|(_, n, _)| *n).collect();
        let child = self.launch("game-companion-sound.conf", conf, &names, "sound chains")?;
        self.child = Some(child);
        Ok(())
    }

    /// The front's child: started, restarted when its config changed, or
    /// ended when there is nothing to hold. True when it (re)started.
    fn front_up(&mut self, conf: &str) -> bool {
        let alive = self.front.as_mut().is_some_and(|c| matches!(c.try_wait(), Ok(None)));
        if alive && conf == self.front_conf {
            return false;
        }
        self.stop_front();
        if conf.is_empty() {
            return false;
        }
        let mut names = Vec::new();
        if conf.contains(&sj(MIC_FEED)) {
            names.push(MIC);
        }
        if conf.contains(&sj(STREAM)) {
            names.push(STREAM);
        }
        crate::log::sound(&format!("== front: {}\n{conf}== end of front", names.join(", ")));
        match self.launch("game-companion-sound-front.conf", conf, &names, "sound front") {
            Ok(child) => {
                self.front = Some(child);
                self.front_conf = conf.to_string();
                self.mic_back_busy = true;
                self.send_later(300, Cmd::MicBack(0));
                true
            }
            Err(why) => {
                crate::log::sound(&format!("front did not start: {why}"));
                false
            }
        }
    }

    fn stop_front(&mut self) {
        if self.front.is_some() {
            self.note_mic_users();
        }
        if let Some(mut c) = self.front.take() {
            let _ = c.kill();
            let _ = c.wait();
            crate::log::write("child", "sound front ended");
        }
        self.front_conf.clear();
    }

    /// Links the mic chain's end to the front's mic (passive: it runs only
    /// while someone records `gc_mic`). After either child (re)started.
    fn link_mic(&mut self) {
        if self.child.is_none() || self.front.is_none() || !self.settings.mic.on {
            return;
        }
        let started = std::time::Instant::now();
        loop {
            let outs = output("pw-link", &["-o"]).unwrap_or_default();
            let ins = output("pw-link", &["-i"]).unwrap_or_default();
            let from = outs.lines().map(str::trim).find(|l| l.starts_with(&format!("{MIC_RAW}:output")));
            let to = ins.lines().map(str::trim).find(|l| l.starts_with(&format!("{MIC_FEED}:input")));
            if let (Some(from), Some(to)) = (from, to) {
                let ok = quiet("pw-link", &["-P", from, to]);
                crate::log::sound(&format!("mic linked to the front: {}", if ok { "yes" } else { "FAILED" }));
                return;
            }
            if started.elapsed() > std::time::Duration::from_secs(3) {
                crate::log::sound(&format!("mic not linked: {} {}", if from.is_some() { "" } else { MIC_RAW }, if to.is_some() { "" } else { MIC_FEED }));
                return;
            }
            std::thread::sleep(std::time::Duration::from_millis(100));
        }
    }

    /// Starts a `pipewire -c` child with `conf` (written to the runtime dir
    /// as `file`) and waits until the nodes `names` exist.
    fn launch(&mut self, file: &str, conf: &str, names: &[&str], what: &str) -> Result<std::process::Child, String> {
        use std::os::unix::process::CommandExt;
        let path = conf_path(file).ok_or("no XDG_RUNTIME_DIR")?;
        std::fs::write(&path, conf).map_err(|e| e.to_string())?;
        let before_sink = output("pactl", &["get-default-sink"]).unwrap_or_default().trim().to_string();
        let before_source = output("pactl", &["get-default-source"]).unwrap_or_default().trim().to_string();
        let mut cmd = std::process::Command::new("pipewire");
        cmd.arg("-c").arg(&path).stdin(std::process::Stdio::null()).stdout(std::process::Stdio::null()).stderr(std::process::Stdio::piped());
        // SAFETY: prctl only sets a flag on the child; no allocation.
        unsafe {
            cmd.pre_exec(|| {
                libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM);
                Ok(())
            });
        }
        let mut child = cmd.spawn().map_err(|e| if e.kind() == std::io::ErrorKind::NotFound { "pipewire is not installed".to_string() } else { e.to_string() })?;
        crate::log::write("child", &format!("{what} started (pid {})", child.id()));
        // PipeWire's own warnings and errors (xruns, failed links) into the
        // sound log, at most 400 lines per run.
        if let Some(err) = child.stderr.take() {
            let what = what.to_string();
            std::thread::Builder::new()
                .name("sound-stderr".into())
                .spawn(move || {
                    use std::io::BufRead;
                    let mut n = 0;
                    for line in std::io::BufReader::new(err).lines().map_while(Result::ok) {
                        n += 1;
                        if n <= 400 {
                            crate::log::sound(&format!("pipewire ({what}): {line}"));
                        } else if n == 401 {
                            crate::log::sound(&format!("pipewire ({what}): (more lines left out)"));
                        }
                    }
                    crate::log::sound(&format!("pipewire child ended ({what})"));
                })
                .ok();
        }
        // Wait until the nodes exist (or the child ends: a bad config).
        let started = std::time::Instant::now();
        loop {
            if let Ok(Some(status)) = child.try_wait() {
                return Err(format!("pipewire ended at once ({status})"));
            }
            if let Some(dump) = output("pw-dump", &[]) {
                self.ids = node_ids(&dump);
                if names.iter().all(|n| self.ids.contains_key(*n)) {
                    break;
                }
            }
            if started.elapsed() > std::time::Duration::from_secs(5) {
                let _ = child.kill();
                let _ = child.wait();
                return Err(format!("{} did not appear", names.join(", ")));
            }
            std::thread::sleep(std::time::Duration::from_millis(150));
        }
        // A virtual sink or source must never become the default (its sound
        // goes to the default: a loop). Put back what was there.
        let now_sink = output("pactl", &["get-default-sink"]).unwrap_or_default().trim().to_string();
        if ours(&now_sink) && !before_sink.is_empty() && !ours(&before_sink) {
            quiet("pactl", &["set-default-sink", &before_sink]);
        }
        let now_source = output("pactl", &["get-default-source"]).unwrap_or_default().trim().to_string();
        if ours(&now_source) && !before_source.is_empty() && !ours(&before_source) {
            quiet("pactl", &["set-default-source", &before_source]);
        }
        Ok(child)
    }

    /// `pactl subscribe` while the chains run: a new stream → look again.
    fn watch(&mut self) {
        use std::io::BufRead;
        use std::os::unix::process::CommandExt;
        if self.watcher.as_mut().is_some_and(|c| matches!(c.try_wait(), Ok(None))) {
            return;
        }
        let mut cmd = tool("pactl");
        cmd.arg("subscribe").stdout(std::process::Stdio::piped());
        // SAFETY: as above.
        unsafe {
            cmd.pre_exec(|| {
                libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM);
                Ok(())
            });
        }
        let Ok(mut child) = cmd.spawn() else { return };
        let Some(out) = child.stdout.take() else { return };
        let me = self.me.clone();
        std::thread::Builder::new()
            .name("sound-watch".into())
            .spawn(move || {
                for line in std::io::BufReader::new(out).lines().map_while(Result::ok) {
                    let cmds: &[Cmd] = match stream_event(&line) {
                        Some('n') => &[Cmd::Refresh, Cmd::GameSound],
                        Some(_) => &[Cmd::GameSound],
                        None if line.contains("on source-output") => &[Cmd::MicNote],
                        None => continue,
                    };
                    if cmds.iter().any(|c| me.send(c.clone()).is_err()) {
                        break;
                    }
                }
            })
            .ok();
        self.watcher = Some(child);
    }

    fn eq(&mut self, key: &str, eq: &[f64; 6]) {
        if let Some((_, node, _)) = CHANNELS.iter().find(|(k, _, _)| *k == key) {
            self.set_props(node, &eq_params(eq));
            // Read it back: what the filter now holds (MN, 2026-11-16: no
            // difference heard when switching presets).
            let held = self.ids.get(*node).and_then(|id| output("pw-cli", &["enum-params", &id.to_string(), "Props"])).map(|t| held_params(&t)).unwrap_or_else(|| "(not read)".into());
            crate::log::sound(&format!("eq {key}: asked {eq:?}; the filter holds {held}"));
        }
    }

    fn set_props(&mut self, node: &str, props: &str) {
        if self.child.is_none() {
            return;
        }
        let id = match self.ids.get(node) {
            Some(id) => *id,
            None => {
                self.ids = output("pw-dump", &[]).map(|d| node_ids(&d)).unwrap_or_default();
                match self.ids.get(node) {
                    Some(id) => *id,
                    None => return,
                }
            }
        };
        if !quiet("pw-cli", &["set-param", &id.to_string(), "Props", props]) {
            // The id may be stale (the child restarted): once more, fresh.
            self.ids = output("pw-dump", &[]).map(|d| node_ids(&d)).unwrap_or_default();
            if let Some(id) = self.ids.get(node) {
                quiet("pw-cli", &["set-param", &id.to_string(), "Props", props]);
            }
        }
    }

    fn volumes(&self) {
        if self.child.is_none() {
            return;
        }
        let (game, chat) = chatmix(self.settings.chatmix);
        let mut vols = Vec::new();
        for (key, node, _) in CHANNELS {
            let base = self.settings.channels.get(key).map_or(100, |c| c.volume.min(150));
            let v = match key {
                "game" => base * game / 100,
                "chat" => base * chat / 100,
                _ => base,
            };
            quiet("pactl", &["set-sink-volume", node, &format!("{v}%")]);
            vols.push(format!("{key} {v}%"));
        }
        crate::log::sound(&format!("volumes: {}", vols.join(", ")));
    }

    /// Lists the streams, moves each onto its channel (when `move_them`),
    /// tells the Qt side.
    fn streams(&mut self, move_them: bool) {
        let (Some(inputs), Some(sinks)) = (output("pactl", &["-f", "json", "list", "sink-inputs"]), output("pactl", &["-f", "json", "list", "sinks"])) else { return };
        let mut apps = parse_apps(&inputs, &sinks);
        self.pinned.retain(|i, _| apps.iter().any(|a| a.index == *i));
        if move_them && self.child.is_some() {
            let free: Vec<App> = apps.iter().filter(|a| !self.pinned.contains_key(&a.index)).cloned().collect();
            for (index, sink) in moves(&free, &self.settings, &self.game, &self.proc_root) {
                let ok = quiet("pactl", &["move-sink-input", &index.to_string(), sink]);
                let who = apps.iter().find(|a| a.index == index).map(|a| if a.binary.is_empty() { a.name.clone() } else { a.binary.clone() }).unwrap_or_default();
                crate::log::sound(&format!("stream {index} ({who}) → {sink}{}", if ok { "" } else { " FAILED" }));
                if ok {
                    if let Some(a) = apps.iter_mut().find(|a| a.index == index) {
                        a.sink = sink.to_string();
                    }
                }
            }
        }
        let listed = apps
            .into_iter()
            .map(|a| {
                let key = CHANNELS.iter().find(|(_, n, _)| *n == a.sink).map(|(k, _, _)| k.to_string()).unwrap_or_default();
                (a, key)
            })
            .collect();
        (self.tell)(Event::Apps(listed));
    }

    /// Runs or ends the level meter: `parec` of the finished mic
    /// (after its gate), 16 kHz mono, read in 100 ms pieces on its own
    /// thread; a change is told only when it shows.
    fn meter(&mut self) {
        use std::io::Read;
        use std::os::unix::process::CommandExt;
        let want = self.meter_wanted && self.child.is_some() && self.settings.mic.on;
        if !want {
            if let Some(mut m) = self.meter.take() {
                let _ = m.kill();
                let _ = m.wait();
                (self.tell)(Event::Level(0, false));
            }
            return;
        }
        if self.meter.as_mut().is_some_and(|c| matches!(c.try_wait(), Ok(None))) {
            return;
        }
        // parec (libpulse, beside pactl): plain samples on stdout, and a
        // latency of 100 ms keeps its wake-ups few.
        let mut cmd = tool("parec");
        cmd.args(["--raw", "--format=s16le", "--rate=16000", "--channels=1", "--latency-msec=100", &format!("--device={MIC}")]).stdout(std::process::Stdio::piped());
        // SAFETY: as above.
        unsafe {
            cmd.pre_exec(|| {
                libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM);
                Ok(())
            });
        }
        let Ok(mut child) = cmd.spawn() else { return };
        let Some(mut out) = child.stdout.take() else { return };
        let me = self.me.clone();
        std::thread::Builder::new()
            .name("sound-meter".into())
            .spawn(move || {
                let mut buf = vec![0u8; 3200];
                let mut last = (255u8, false);
                while out.read_exact(&mut buf).is_ok() {
                    let (level, voice) = level_of(&buf);
                    if (level as i16 - last.0 as i16).abs() >= 3 || voice != last.1 {
                        last = (level, voice);
                        if me.send(Cmd::Level(level, voice)).is_err() {
                            break;
                        }
                    }
                }
            })
            .ok();
        self.meter = Some(child);
    }

    /// One `parec` per channel on its monitor (8 kHz mono, 100 ms blocks),
    /// only while the MIXER shows and the chains run; a level is told only
    /// when it changed.
    fn channel_meters(&mut self) {
        use std::io::Read;
        use std::os::unix::process::CommandExt;
        let want = self.channel_meters_wanted && self.child.is_some();
        let alive = !self.channel_meters.is_empty() && self.channel_meters.iter_mut().all(|c| matches!(c.try_wait(), Ok(None)));
        if want && alive {
            return;
        }
        for mut m in self.channel_meters.drain(..) {
            let _ = m.kill();
            let _ = m.wait();
        }
        if !want {
            for i in 0..CHANNELS.len() {
                (self.tell)(Event::ChannelLevel(i as u8, 0));
            }
            return;
        }
        for (i, (_, node, _)) in CHANNELS.iter().enumerate() {
            let mut cmd = tool("parec");
            cmd.args(["--raw", "--format=s16le", "--rate=8000", "--channels=1", "--latency-msec=100", &format!("--device={node}.monitor")]).stdout(std::process::Stdio::piped());
            // SAFETY: as above.
            unsafe {
                cmd.pre_exec(|| {
                    libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM);
                    Ok(())
                });
            }
            let Ok(mut child) = cmd.spawn() else { continue };
            let Some(mut out) = child.stdout.take() else { continue };
            let me = self.me.clone();
            std::thread::Builder::new()
                .name("sound-chmeter".into())
                .spawn(move || {
                    let mut buf = vec![0u8; 1600];
                    let mut last = 255u8;
                    while out.read_exact(&mut buf).is_ok() {
                        let (level, _) = level_of(&buf);
                        if (level as i16 - last as i16).abs() >= 3 {
                            last = level;
                            if me.send(Cmd::ChannelLevel(i as u8, level)).is_err() {
                                break;
                            }
                        }
                    }
                })
                .ok();
            self.channel_meters.push(child);
        }
    }

    /// The hear test: 10 s of the finished mic into a file in the runtime
    /// dir, then played back (to the default output), then deleted.
    fn hear(&mut self) {
        use std::os::unix::process::CommandExt;
        if self.hearing || self.child.is_none() || !self.settings.mic.on {
            return;
        }
        let Some(dir) = conf_path("game-companion-sound.conf").and_then(|p| p.parent().map(Path::to_path_buf)) else { return };
        let file = dir.join("game-companion-mic-test.wav");
        let me = self.me.clone();
        self.hearing = true;
        std::thread::Builder::new()
            .name("sound-hear".into())
            .spawn(move || {
                // This thread waits for both children: PR_SET_PDEATHSIG holds.
                let run = |mut cmd: std::process::Command, secs: u64| {
                    // SAFETY: as above.
                    unsafe {
                        cmd.pre_exec(|| {
                            libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM);
                            Ok(())
                        });
                    }
                    let Ok(mut c) = cmd.spawn() else { return };
                    let end = std::time::Instant::now() + std::time::Duration::from_secs(secs);
                    while matches!(c.try_wait(), Ok(None)) && std::time::Instant::now() < end {
                        std::thread::sleep(std::time::Duration::from_millis(100));
                    }
                    let _ = c.kill();
                    let _ = c.wait();
                };
                let _ = me.send(Cmd::Hearing("recording".into()));
                let mut rec = tool("pw-record");
                rec.args(["--target", MIC, "--rate", "48000", "--channels", "1"]).arg(&file).stdout(std::process::Stdio::null());
                run(rec, 10);
                let _ = me.send(Cmd::Hearing("playing".into()));
                let mut play = tool("pw-play");
                play.arg(&file).stdout(std::process::Stdio::null());
                run(play, 12);
                let _ = std::fs::remove_file(&file);
                let _ = me.send(Cmd::Hearing(String::new()));
            })
            .ok();
    }

    /// A snapshot of the graph into the sound log, on its own thread (pw-top
    /// takes a few seconds): versions, clock settings, cards and profiles,
    /// sinks, sources, the streams and where they play, our sinks' volumes,
    /// pw-top's rates, quantum and errors, the child's CPU.
    fn report(&mut self, delay: u64) {
        (self.tell)(Event::Reporting(true));
        let pid = self.child.as_ref().map(std::process::Child::id);
        let me = self.me.clone();
        let proc_root = self.proc_root.clone();
        std::thread::Builder::new()
            .name("sound-report".into())
            .spawn(move || {
                std::thread::sleep(std::time::Duration::from_secs(delay));
                crate::log::sound(&snapshot(pid, &proc_root));
                let _ = me.send(Cmd::Reported);
            })
            .ok();
    }

    /// Duck while I talk: a `parec` of the finished mic (8 kHz mono, 40 ms
    /// blocks) read on its own thread; `Ducking` turns its blocks into the
    /// channels' duck, told only when it changes.
    fn ducker(&mut self) {
        use std::io::Read;
        use std::os::unix::process::CommandExt;
        let want = self.settings.mic.duck && self.settings.mic.on && self.child.is_some();
        if !want {
            self.stop_ducker();
            return;
        }
        if self.ducker.as_mut().is_some_and(|c| matches!(c.try_wait(), Ok(None))) {
            return;
        }
        let mut cmd = tool("parec");
        cmd.args(["--raw", "--format=s16le", "--rate=8000", "--channels=1", "--latency-msec=40", &format!("--device={MIC}")]).stdout(std::process::Stdio::piped());
        // SAFETY: as above.
        unsafe {
            cmd.pre_exec(|| {
                libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM);
                Ok(())
            });
        }
        let Ok(mut child) = cmd.spawn() else { return };
        let Some(mut out) = child.stdout.take() else { return };
        let me = self.me.clone();
        let mut ducking = Ducking::new(duck_db(self.settings.mic.duck_db));
        std::thread::Builder::new()
            .name("sound-duck".into())
            .spawn(move || {
                let mut buf = vec![0u8; 640];
                while out.read_exact(&mut buf).is_ok() {
                    let (_, voice) = level_of(&buf);
                    if let Some(db) = ducking.step(voice, 40) {
                        if me.send(Cmd::Duck(db)).is_err() {
                            break;
                        }
                    }
                }
            })
            .ok();
        self.ducker = Some(child);
    }

    fn stop_ducker(&mut self) {
        if let Some(mut d) = self.ducker.take() {
            let _ = d.kill();
            let _ = d.wait();
        }
        self.duck(0.0);
    }

    /// Sets every channel's duck (dB, 0 = full).
    fn duck(&mut self, db: f64) {
        if (db - self.ducked).abs() < 0.01 || self.child.is_none() {
            self.ducked = if self.child.is_none() { 0.0 } else { self.ducked };
            return;
        }
        self.ducked = db;
        let props = format!("{{ params = [ \"duck:Mult\" {:.6} ] }}", db_to_linear(db));
        for (_, node, _) in CHANNELS {
            self.set_props(node, &props);
        }
    }

    fn stop_child(&mut self) {
        if let Some(mut d) = self.ducker.take() {
            let _ = d.kill();
            let _ = d.wait();
        }
        self.ducked = 0.0;
        self.game_streams.clear();
        for mut m in self.channel_meters.drain(..) {
            let _ = m.kill();
            let _ = m.wait();
        }
        if let Some(mut m) = self.meter.take() {
            let _ = m.kill();
            let _ = m.wait();
        }
        if let Some(mut c) = self.child.take() {
            let _ = c.kill();
            let _ = c.wait();
            crate::log::write("child", "sound chains ended");
        }
        self.running_conf.clear();
        self.ids.clear();
    }

    fn stop(&mut self) {
        self.stop_child();
        self.stop_front();
        if let Some(mut w) = self.watcher.take() {
            let _ = w.kill();
            let _ = w.wait();
        }
    }
}

/// 100 ms of 16-bit mono: the level 0 to 100 (−60 to 0 dBFS) and whether a
/// voice passes (the gate leaves near silence when closed).
/// CPU ticks (user + system) of a process.
fn ticks(proc_root: &Path, pid: u32) -> Option<u64> {
    let stat = std::fs::read_to_string(proc_root.join(pid.to_string()).join("stat")).ok()?;
    let rest = &stat[stat.rfind(')')? + 2..];
    let f: Vec<&str> = rest.split_whitespace().collect();
    Some(f.get(11)?.parse::<u64>().ok()? + f.get(12)?.parse::<u64>().ok()?)
}

/// The text of a snapshot (see `Worker::report`). Only names, formats,
/// volumes and timings: no media titles.
fn snapshot(child: Option<u32>, proc_root: &Path) -> String {
    let run = |name: &str, args: &[&str]| -> String {
        match tool(name).args(args).output() {
            Ok(o) => {
                let mut t = String::from_utf8_lossy(&o.stdout).into_owned();
                if !o.status.success() {
                    t.push_str(&format!("({name} failed: {})", String::from_utf8_lossy(&o.stderr).trim()));
                }
                t
            }
            Err(e) => format!("({name}: {e})"),
        }
    };
    let keep = |text: String, marks: &[&str]| -> String {
        text.lines().filter(|l| marks.iter().any(|m| l.trim_start().starts_with(m))).collect::<Vec<_>>().join("\n")
    };
    let mut o = String::from("== snapshot\n");
    o.push_str(&format!("-- versions\n{}", run("pipewire", &["--version"])));
    o.push_str(&format!("-- clock (pw-metadata settings)\n{}", run("pw-metadata", &["-n", "settings", "0"])));
    o.push_str(&format!("-- defaults\n{}\n", keep(run("pactl", &["info"]), &["Server Name", "Default Sample", "Default Channel", "Default Sink", "Default Source"])));
    o.push_str(&format!("-- cards\n{}\n", keep(run("pactl", &["list", "cards"]), &["Name:", "Active Profile:", "device.description"])));
    o.push_str(&format!("-- sinks\n{}", run("pactl", &["list", "sinks", "short"])));
    o.push_str(&format!("-- sink volumes\n{}\n", keep(run("pactl", &["list", "sinks"]), &["Name:", "Volume:", "Sample Specification:", "Mute:"])));
    o.push_str(&format!("-- sources\n{}", run("pactl", &["list", "sources", "short"])));
    o.push_str(&format!(
        "-- streams\n{}\n",
        keep(run("pactl", &["list", "sink-inputs"]), &["Sink Input #", "Sink:", "Sample Specification:", "Volume:", "Mute:", "application.process.binary", "node.name"])
    ));
    o.push_str(&format!("-- easyeffects running: {}\n", easyeffects_running(proc_root)));
    let before = child.and_then(|p| ticks(proc_root, p));
    let started = std::time::Instant::now();
    // pw-top: the last of four looks (each a second apart).
    let top = run("pw-top", &["-b", "-n", "4"]);
    let last: Vec<&str> = top.lines().collect();
    let from = last.iter().rposition(|l| l.trim_start().starts_with("S ") && l.contains("QUANT")).unwrap_or(0);
    o.push_str(&format!("-- pw-top (ERR = xruns since start)\n{}\n", last[from..].join("\n")));
    if let (Some(pid), Some(a)) = (child, before) {
        if let Some(b) = ticks(proc_root, pid) {
            // SAFETY: sysconf only reads a value.
            let hz = unsafe { libc::sysconf(libc::_SC_CLK_TCK) }.max(1) as f64;
            let secs = started.elapsed().as_secs_f64().max(0.1);
            o.push_str(&format!("-- sound child (pid {pid}) CPU: {:.1} % of one core\n", (b - a) as f64 / hz / secs * 100.0));
        }
    }
    o.push_str("== end of snapshot");
    o
}

/// The filter's values from `pw-cli enum-params <id> Props`: each
/// `String "name"` followed by its `Float`, as "name=value" pairs.
pub fn held_params(text: &str) -> String {
    let mut out = Vec::new();
    let mut name: Option<String> = None;
    for line in text.lines().map(str::trim) {
        if let Some(rest) = line.strip_prefix("String ") {
            let n = rest.trim_matches('"');
            name = (n.starts_with("pre:") || n.starts_with('b') && n.contains(":Gain")).then(|| n.to_string());
        } else if let (Some(n), Some(v)) = (name.take(), line.strip_prefix("Float ")) {
            let v: f64 = v.trim().parse().unwrap_or(f64::NAN);
            out.push(format!("{n}={v:.2}"));
        }
    }
    if out.is_empty() {
        "(nothing)".into()
    } else {
        out.join(" ")
    }
}

/// Duck while I talk: down at once when the mic opens, held 500 ms after
/// the last word, back up 4 dB per 40 ms (about 120 ms from -12 dB).
pub struct Ducking {
    target: f64,
    hold_ms: u32,
    now: f64,
}

impl Ducking {
    pub fn new(target: f64) -> Self {
        Self { target, hold_ms: 0, now: 0.0 }
    }

    /// One block: whether a voice passes, its length. The new duck (dB)
    /// when it changed.
    pub fn step(&mut self, voice: bool, block_ms: u32) -> Option<f64> {
        self.hold_ms = if voice { 500 } else { self.hold_ms.saturating_sub(block_ms) };
        let goal = if self.hold_ms > 0 { self.target } else { 0.0 };
        let next = if goal < self.now { goal } else { (self.now + 4.0).min(goal) };
        if (next - self.now).abs() < 0.01 {
            return None;
        }
        self.now = next;
        Some(next)
    }
}

pub fn level_of(pcm: &[u8]) -> (u8, bool) {
    let n = pcm.len() / 2;
    if n == 0 {
        return (0, false);
    }
    let sum: f64 = (0..n).map(|i| f64::from(i16::from_le_bytes([pcm[2 * i], pcm[2 * i + 1]])) / 32768.0).map(|v| v * v).sum();
    let rms = (sum / n as f64).sqrt();
    let db = if rms > 0.0 { 20.0 * rms.log10() } else { -120.0 };
    let level = ((db + 60.0) / 60.0 * 100.0).clamp(0.0, 100.0).round() as u8;
    (level, db > -50.0)
}

/// How many times a click's streams are looked at again, and when (ms
/// after the click, then after the look before).
const RECHECKS: u8 = 3;
const RECHECK_MS: [u64; 3] = [250, 750, 2000];
/// The waits between `mic_back`'s looks after the front started.
const MIC_BACK_MS: [u64; 3] = [1000, 3000, 8000];
/// The note of programs that recorded our mic (runtime dir).
const MIC_USERS: &str = "game-companion-mic-users";

/// Streams a click pinned to a channel that now play somewhere else:
/// (index, the channel's sink).
pub fn strays(apps: &[App], pinned: &BTreeMap<u64, String>) -> Vec<(u64, &'static str)> {
    apps.iter()
        .filter_map(|a| {
            let key = pinned.get(&a.index)?;
            let (_, node, _) = CHANNELS.iter().find(|(k, _, _)| k == key)?;
            (a.sink != *node).then_some((a.index, *node))
        })
        .collect()
}

/// Whether two asks change the same thing (then only the newer counts).
fn same_target(a: &Cmd, b: &Cmd) -> bool {
    match (a, b) {
        (Cmd::Eq(x, _), Cmd::Eq(y, _)) | (Cmd::Send(x, _), Cmd::Send(y, _)) => x == y,
        (Cmd::Move(x, _), Cmd::Move(y, _)) => x == y,
        (Cmd::Recheck(_), Cmd::Recheck(_)) | (Cmd::MicBack(_), Cmd::MicBack(_)) | (Cmd::MicNote, Cmd::MicNote) | (Cmd::GameSound, Cmd::GameSound) => true,
        (Cmd::ChannelLevel(x, _), Cmd::ChannelLevel(y, _)) => x == y,
        (Cmd::ChannelMeters(_), Cmd::ChannelMeters(_)) | (Cmd::Duck(_), Cmd::Duck(_)) | (Cmd::DuckPrefs(..), Cmd::DuckPrefs(..)) | (Cmd::Voices(..), Cmd::Voices(..)) => true,
        (Cmd::Apply(_), Cmd::Apply(_)) | (Cmd::Level(..), Cmd::Level(..)) | (Cmd::Meter(_), Cmd::Meter(_)) | (Cmd::Volumes(_), Cmd::Volumes(_)) | (Cmd::Gate(..), Cmd::Gate(..)) | (Cmd::Game(_), Cmd::Game(_)) => true,
        _ => false,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn app(index: u64, name: &str, binary: &str, pid: u32, sink: &str) -> App {
        App { index, sink: sink.into(), name: name.into(), binary: binary.into(), pid, node: String::new() }
    }

    #[test]
    fn filter_values_read_back() {
        let t = "Object: size 96\n  Prop: key params\n    Struct: size 72\n      String \"pre:Mult\"\n      Float 0.562341\n      String \"b1:Gain\"\n      Float 6.000000\n      String \"b1:Freq\"\n      Float 80.0\n";
        assert_eq!(held_params(t), "pre:Mult=0.56 b1:Gain=6.00");
        assert_eq!(held_params(""), "(nothing)");
    }

    #[test]
    fn radio_goes_on_music() {
        let a = App { index: 1, sink: String::new(), name: "game-companion-radio".into(), binary: "mpv".into(), pid: 0, node: String::new() };
        assert_eq!(channel_for(&a, &BTreeMap::new(), &GameAudio::default(), Path::new("/nonexistent")), "music");
    }

    #[test]
    fn level_from_pcm() {
        assert_eq!(level_of(&[0u8; 3200]), (0, false));
        let loud: Vec<u8> = (0..1600).flat_map(|i| if i % 2 == 0 { 16384i16 } else { -16384 }.to_le_bytes()).collect();
        let (level, voice) = level_of(&loud);
        assert!(voice && (88..=92).contains(&level), "{level}");
        let faint: Vec<u8> = (0..1600).flat_map(|i| if i % 2 == 0 { 50i16 } else { -50 }.to_le_bytes()).collect();
        assert!(!level_of(&faint).1);
    }

    #[test]
    fn pro_audio_inputs_are_aux() {
        let s = SoundSettings {
            on: true,
            mic: Mic { on: true, echo: false, device: "alsa_input.usb-Yamaha_Steinberg_UR22mkII-00.pro-input-0".into(), channel: "FR".into(), ..Mic::default() },
            ..SoundSettings::default()
        };
        assert!(config(&s, &Installed::default()).contains("audio.position = [ AUX1 ] stream.dont-remix"));
    }

    #[test]
    fn chatmix_like_sonar() {
        assert_eq!(chatmix(0), (100, 100));
        assert_eq!(chatmix(-100), (100, 0));
        assert_eq!(chatmix(40), (60, 100));
        assert_eq!(chatmix(500), (0, 100));
    }

    #[test]
    fn config_has_channels_and_no_mic_by_default() {
        let c = config(&SoundSettings::default(), &Installed::default());
        for (_, node, _) in CHANNELS {
            assert!(c.contains(&format!("node.name = \"{node}\"")), "{node}");
        }
        assert!(!c.contains(MIC));
        assert!(!c.contains("echo-cancel"));
        assert!(c.contains("name = b5 label = bq_highshelf control = { \"Freq\" = 9000.0 \"Q\" = 0.70 \"Gain\" = 0.00 }"));
        // Chat starts with Sonar's "Sprache".
        assert!(c.contains("name = b1 label = bq_lowshelf control = { \"Freq\" = 80.0 \"Q\" = 0.70 \"Gain\" = -4.00 }"));
    }

    #[test]
    fn voices_on_the_chat_channel() {
        let mut s = SoundSettings::default();
        let inst = Installed { rnnoise: Some(PathBuf::from("/x/rn.so")), ..Installed::default() };
        // Off by default: no rnnoise anywhere (no CPU).
        assert!(!config(&s, &inst).contains("rn.so"));
        s.voices.on = true;
        let c = config(&s, &inst);
        // Only the chat channel, rnnoise in front of its EQ.
        assert_eq!(c.matches("rn.so").count(), 1);
        let chat = &c[c.find("\"Game Companion Chat\"").unwrap()..c.find("\"Game Companion Medien\"").unwrap()];
        assert!(chat.contains("plugin = \"/x/rn.so\" label = noise_suppressor_mono"));
        assert!(chat.contains("{ output = \"cp:Out\" input = \"rn:Input\" }"));
        assert!(chat.contains("{ output = \"cp:Out\" input = \"mix:In 2\" }"));
        assert!(chat.contains("{ output = \"rn:Output\" input = \"mix:In 1\" }"));
        assert!(chat.contains("{ output = \"mix:Out\" input = \"pre:In\" }"));
        assert!(chat.contains("inputs = [ \"cp:In\" ]\n        outputs = [ \"duck:Out\" ]"));
        assert!(chat.contains("\"Gain 1\" = 1.0 \"Gain 2\" = 0.0"));
        // An older rnnoise: no "Dry Mix" (an unknown control would stop the
        // chain), 60 % sets the gate at about 26 %.
        assert!(!chat.contains("Dry Mix"));
        assert!(chat.contains("\"VAD Threshold (%)\" = 25.7 \"VAD Grace Period (ms)\" = 300 }"));
        let inst = Installed { rnnoise_dry: true, ..inst };
        let c = config(&s, &inst);
        assert!(c.contains("\"VAD Threshold (%)\" = 0.0 \"VAD Grace Period (ms)\" = 300 \"Dry Mix\" = 0.100 }"));
        assert_eq!(c.matches('{').count(), c.matches('}').count());
        assert_eq!(c.matches('[').count(), c.matches(']').count());
        // Without rnnoise the switch changes nothing.
        assert!(!config(&s, &Installed::default()).contains("noise_suppressor"));
    }

    #[test]
    fn voices_strength() {
        assert_eq!(voices_values(0, true), (0.7, 0.0));
        assert_eq!(voices_values(70, true), (0.0, 0.0));
        assert_eq!(voices_values(100, true), (0.0, 60.0));
        assert_eq!(voices_values(500, true), (0.0, 60.0));
        assert_eq!(voices_values(30, false), (0.0, 0.0));
        assert_eq!(voices_values(100, false), (0.0, 60.0));
        assert_eq!(voices_params(85, true, false), "{ params = [ \"rn:VAD Threshold (%)\" 30.0 \"mix:Gain 1\" 1.0 \"mix:Gain 2\" 0.0 \"rn:Dry Mix\" 0.000 ] }");
        // "Hear it": only the plain voice.
        assert_eq!(voices_params(60, false, true), "{ params = [ \"rn:VAD Threshold (%)\" 25.7 \"mix:Gain 1\" 0.0 \"mix:Gain 2\" 1.0 ] }");
        assert!(names_dry_mix(b"xx\0VAD Threshold (%)\0Dry Mix\0yy"));
        assert!(!names_dry_mix(b"VAD Threshold (%)\0Dry Mixer"));
        // Old settings without "voices" read as off at 60 %.
        let s: SoundSettings = serde_json::from_str("{\"on\":true}").unwrap();
        assert_eq!(s.voices, Voices { on: false, strength: 60 });
    }

    #[test]
    fn config_with_mic_and_stream() {
        let mut s = SoundSettings::default();
        s.mic.on = true;
        s.mic.device = "alsa_input.usb-Yamaha_Corporation_Steinberg_UR22mkII-00.pro-input-0".into();
        s.mic.channel = "AUX0".into();
        s.stream.on = true;
        let inst = Installed { rnnoise: Some(PathBuf::from("/x/rn.so")), compressor: None, limiter: Some(PathBuf::from("/x/lim.so")), level_gate: Some(PathBuf::from("/x/gate.so")), rnnoise_dry: false };
        let c = config(&s, &inst);
        assert!(c.contains("libpipewire-module-echo-cancel"));
        assert!(c.contains("audio.position = [ AUX0 AUX1 ]"));
        // The canceller only listens (monitor mode): no channel plays
        // through it.
        assert!(c.contains("monitor.mode = true"));
        assert!(c.contains("node.latency = \"1920/48000\""));
        assert!(c.contains("node.force-quantum = 1920"));
        assert!(c.contains("playback.props = { node.name = \"sonar_game.out\" node.passive = true }"));
        assert!(!c.contains("target.object = \"gc_aec.reference\""));
        assert!(c.contains("\"VAD Threshold (%)\" = 60.0 \"VAD Grace Period (ms)\" = 500 \"Retroactive VAD Grace (ms)\" = 100"));
        assert!(c.contains("webrtc.noise_suppression = false webrtc.gain_control = false"));
        assert!(c.contains("{ output = \"rn:Output\" input = \"lvl:Input\" }"));
        assert!(c.contains("{ output = \"lvl:Output\" input = \"m1:In\" }"));
        assert!(c.contains("\"Threshold (dB)\" = -50.0"));
        // The gain comes first (12 dB), the limiter last.
        assert!(c.contains("name = gain label = linear control = { \"Mult\" = 3.981072"));
        assert!(c.contains("{ output = \"gain:Out\" input = \"rn:Input\" }"));
        assert!(c.contains("{ output = \"m5:Out\" input = \"hp:In\" }"));
        assert!(c.contains("{ output = \"hp:Out\" input = \"lim:Input 1\" }"));
        assert!(c.contains("{ output = \"hp:Out\" input = \"lim:Input 2\" }"));
        assert!(c.contains("inputs = [ \"gain:In\" ]\n        outputs = [ \"lim:Output 1\" ]"));
        // The default mic preset ("Clear voice") in the voice bands.
        assert!(c.contains("name = m4 label = bq_peaking control = { \"Freq\" = 4000.0 \"Q\" = 1.00 \"Gain\" = 3.00 }"));
        // The chain ends in a plain output; the mic others pick is the
        // front's, which never restarts with the chains.
        assert!(c.contains("playback.props = { node.name = \"gc_mic.raw\" audio.position = [ MONO ] node.autoconnect = false node.passive = true }"));
        assert!(!c.contains("node.name = \"gc_mic\""));
        let f = front_config(&s);
        assert!(f.contains("capture.props = { node.name = \"gc_mic.feed\" audio.position = [ MONO ] node.autoconnect = false node.passive = true }"));
        assert!(f.contains("node.name = \"gc_mic\" node.description = \"Game Companion Mikro\" media.class = Audio/Source"));
        assert!(f.contains("node.name = \"gc_stream\" node.description = \"Game Companion Stream\" media.class = Audio/Source"));
        assert!(!c.contains("node.name = \"gc_stream\""));
        assert_eq!(f.matches('{').count(), f.matches('}').count());
        assert_eq!(front_config(&SoundSettings::default()), "");
        // Music is not in the stream by default.
        assert!(c.contains("node.name = \"gc_send_music.out\" target.object = \"gc_stream_in\" node.passive = true channelmix.normalize = false channelVolumes = [ 0.0000 0.0000 ]"));
        // Every channel has its duck, last, at full.
        assert!(c.contains("{ output = \"b5:Out\" input = \"duck:In\" }"));
        assert_eq!(c.matches("name = duck label = linear control = { \"Mult\" = 1.0").count(), CHANNELS.len());
        // Braces balance (a broken file would stop the child).
        assert_eq!(c.matches('{').count(), c.matches('}').count());
        assert_eq!(c.matches('[').count(), c.matches(']').count());
        // Even out is its own switch: off by default, then the gentle sc4m.
        let mut inst = inst;
        inst.compressor = Some(PathBuf::from("/x/sc4m.so"));
        let c = config(&s, &inst);
        assert!(c.contains("\"Ratio (1:n)\" = 1.0 \"Knee radius (dB)\" = 8.0 \"Makeup gain (dB)\" = 0.0"));
        assert!(c.contains("{ output = \"hp:Out\" input = \"comp:Input\" }"));
        assert!(c.contains("{ output = \"comp:Output\" input = \"lim:Input 2\" }"));
        s.mic.even_out = true;
        s.mic.voice = false;
        let c = config(&s, &inst);
        assert!(c.contains("\"Ratio (1:n)\" = 2.0"));
        assert!(c.contains("label = bq_highpass control = { \"Freq\" = 5.0"));
    }

    #[test]
    fn ducking_goes_down_at_once_and_back_slowly() {
        let mut d = Ducking::new(-12.0);
        assert_eq!(d.step(false, 40), None);
        assert_eq!(d.step(true, 40), Some(-12.0));
        assert_eq!(d.step(true, 40), None);
        // Held 500 ms after the last word.
        let mut held = 0;
        while d.step(false, 40).is_none() {
            held += 40;
        }
        assert!((440..=520).contains(&held), "{held}");
        assert_eq!(d.step(false, 40), Some(-4.0));
        assert_eq!(d.step(false, 40), Some(0.0));
        assert_eq!(d.step(false, 40), None);
        assert_eq!(duck_db(-50.0), -30.0);
        assert_eq!(duck_db(0.0), -3.0);
    }

    #[test]
    fn old_gate_defaults_move_once() {
        let old: Mic = serde_json::from_str(r#"{"on":true,"threshold":85.0,"grace":300}"#).unwrap();
        assert_eq!(old.gate_v, 0);
        let mut m = old.clone();
        assert!(m.update_gate());
        assert_eq!((m.threshold, m.grace, m.gate_v), (60.0, 500, 1));
        assert!(!m.update_gate());
        // Chosen by hand: kept.
        let mut own: Mic = serde_json::from_str(r#"{"threshold":70.0,"grace":800}"#).unwrap();
        own.update_gate();
        assert_eq!((own.threshold, own.grace), (70.0, 800));
        // New settings start on the new values.
        let fresh: SoundSettings = serde_json::from_str("{}").unwrap();
        assert_eq!((fresh.mic.threshold, fresh.mic.grace, fresh.mic.gate_v), (60.0, 500, 1));
    }

    #[test]
    fn bass_boost_lifts_the_bass() {
        // Pre-gain plus the 80 Hz shelf must leave the bass louder than
        // before (Sonar light's −5/+6 left it where it was).
        let (_, v) = PRESETS.iter().find(|(n, _)| *n == "Bass-Boost").unwrap();
        assert!(v[0] + v[1] >= 5.0);
        for (_, v) in PRESETS.iter() {
            assert!(v[0] >= -2.0);
        }
    }

    #[test]
    fn spa_strings_are_escaped() {
        assert_eq!(sj("a\"b\\c\n"), "\"a\\\"b\\\\c\"");
    }

    #[test]
    fn params_for_live_changes() {
        let p = eq_params(&[-5.0, 6.0, 2.0, 0.0, 0.0, 20.0]);
        assert!(p.starts_with("{ params = [ \"pre:Mult\" 0.562341"));
        assert!(p.contains("\"b5:Gain\" 12.00"));
        assert_eq!(send_params(&Send { on: false, volume: 100 }, 2), "{ channelVolumes = [ 0.0000, 0.0000 ] }");
        let mic = |threshold: f64, gain: f64, min: f64| Mic { threshold, gain, min_level: min, ..Mic::default() };
        assert!(gate_params(&mic(150.0, 12.0, -50.0), &[0.0; 5], false).contains("99.0"));
        assert!(gate_params(&mic(60.0, 99.0, -50.0), &[0.0, 0.0, 0.0, 3.0, 20.0], false).contains("\"m4:Gain\" 3.00 \"m5:Gain\" 12.00"));
        assert!(gate_params(&mic(60.0, 99.0, -50.0), &[0.0; 5], false).starts_with("{ params = [ \"gain:Mult\" 31.622777"));
        assert!(gate_params(&mic(60.0, 12.0, -200.0), &[0.0; 5], false).contains("\"lvl:Threshold (dB)\" -70.0"));
        let mut m = mic(60.0, 12.0, -50.0);
        assert!(gate_params(&m, &[0.0; 5], true).ends_with("\"hp:Freq\" 80.0 \"comp:Ratio (1:n)\" 1.0 \"comp:Makeup gain (dB)\" 0.0 ] }"));
        m.voice = false;
        m.even_out = true;
        assert!(gate_params(&m, &[0.0; 5], true).ends_with("\"hp:Freq\" 5.0 \"comp:Ratio (1:n)\" 2.0 \"comp:Makeup gain (dB)\" 3.0 ] }"));
    }

    #[test]
    fn the_log_follows_the_games_streams() {
        let tmp = std::env::temp_dir().join(format!("gc-sound-game-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&tmp);
        for (pid, comm, env) in [(500, "PathOfExileStea", "SteamAppId=2694490\0"), (700, "electron", "")] {
            let d = tmp.join(pid.to_string());
            std::fs::create_dir_all(&d).unwrap();
            std::fs::write(d.join("comm"), format!("{comm}\n")).unwrap();
            std::fs::write(d.join("environ"), env).unwrap();
            std::fs::write(d.join("stat"), format!("{pid} ({comm}) S 1 0 0")).unwrap();
        }
        let game = GameAudio { processes: vec!["pathofexilesteam.exe".into()], steam_appid: Some(2_694_490) };
        let sinks = r#"[{"index":69,"name":"alsa_output.ur22"},{"index":139,"name":"sonar_game"}]"#;
        // pactl's JSON as PipeWire 1.0 gives it: `corked`, the sink's index,
        // `node.latency` among the properties.
        let input = |index: u64, pid: u32, name: &str, sink: u64, corked: bool, latency: &str| {
            serde_json::json!({"index": index, "sink": sink, "corked": corked, "properties": {"application.name": name, "application.process.id": pid.to_string(), "node.name": name, "node.latency": latency}})
        };
        let list = |v: Vec<Value>| Value::Array(v).to_string();
        let first = list(vec![input(596, 500, "PathOfExileSteam.exe", 69, false, "480/48000"), input(216, 700, "Legcord", 69, false, "1024/48000")]);
        let a = game_streams(&first, sinks, "[]", &game, &tmp);
        assert_eq!(a, [GameStream { index: 596, who: "PathOfExileSteam.exe".into(), sink: "alsa_output.ur22".into(), corked: false, latency: "480/48000".into() }]);
        // No game, no streams to follow.
        assert!(game_streams(&first, sinks, "[]", &GameAudio::default(), &tmp).is_empty());
        assert_eq!(stream_changes(&[], &a), ["game stream 596 (PathOfExileSteam.exe) started on alsa_output.ur22, asks for a buffer of 480/48000 (10 ms)"]);
        // Nothing changed: no line.
        assert!(stream_changes(&a, &a).is_empty());
        // Our router moved it; then the game paused it.
        let b = game_streams(&list(vec![input(596, 500, "PathOfExileSteam.exe", 139, false, "480/48000")]), sinks, "[]", &game, &tmp);
        assert_eq!(stream_changes(&a, &b), ["game stream 596 (PathOfExileSteam.exe) now plays to sonar_game (was alsa_output.ur22)"]);
        let c = game_streams(&list(vec![input(596, 500, "PathOfExileSteam.exe", 139, true, "480/48000")]), sinks, "[]", &game, &tmp);
        assert_eq!(stream_changes(&b, &c), ["game stream 596 (PathOfExileSteam.exe) paused by the game"]);
        assert_eq!(stream_changes(&c, &b), ["game stream 596 (PathOfExileSteam.exe) plays again"]);
        // The game ends its stream and opens another with a larger buffer.
        let d = game_streams(&list(vec![input(615, 500, "PathOfExileSteam.exe", 69, true, "2880/48000")]), sinks, "[]", &game, &tmp);
        assert_eq!(
            stream_changes(&b, &d),
            ["game stream 596 (PathOfExileSteam.exe) ended", "game stream 615 (PathOfExileSteam.exe) started on alsa_output.ur22, asks for a buffer of 2880/48000 (60 ms), paused"]
        );
        assert_eq!(stream_changes(&d, &[]), ["game stream 615 (PathOfExileSteam.exe) ended"]);
        // Proton's PipeWire driver: the stream has no process id of its
        // own, its client has (pactl gives the client as a string); a new
        // stream has no sink for a moment.
        let native = |client: &str, name: &str| serde_json::json!({"index": 5865, "client": client, "corked": false, "properties": {"application.name": name, "node.name": name, "node.latency": "480/48000"}}).to_string();
        let clients = r#"[{"index":43,"properties":{"pipewire.sec.pid":"500","application.process.id":"12"}},{"index":44,"properties":{"pipewire.sec.pid":"700"}}]"#;
        let e = game_streams(&format!("[{}]", native("43", "wine")), sinks, clients, &game, &tmp);
        assert_eq!(stream_changes(&[], &e), ["game stream 5865 (wine) started on no device yet, asks for a buffer of 480/48000 (10 ms)"]);
        assert!(game_streams(&format!("[{}]", native("44", "wine")), sinks, clients, &game, &tmp).is_empty(), "another program's client");
        // No client to ask: named like the game's process.
        assert_eq!(game_streams(&format!("[{}]", native("9", "PathOfExileSteam.exe")), sinks, "", &game, &tmp).len(), 1);
        assert!(game_streams(&format!("[{}]", native("9", "PathOfExileSteam.exe")), sinks, "", &GameAudio::default(), &tmp).is_empty());
        assert_eq!(latency_words(""), "not told");
        assert_eq!(latency_words("662/44100"), "662/44100 (15 ms)");
        assert_eq!(latency_words("odd"), "odd");
        // pactl subscribe's lines.
        assert_eq!(stream_event("Event 'new' on sink-input #51"), Some('n'));
        assert_eq!(stream_event("Event 'change' on sink-input #51"), Some('c'));
        assert_eq!(stream_event("Event 'remove' on sink-input #51"), Some('c'));
        assert_eq!(stream_event("Event 'change' on sink #45"), None);
        assert_eq!(stream_event("Event 'new' on source-output #7"), None);
        let _ = std::fs::remove_dir_all(&tmp);
    }

    #[test]
    fn streams_go_to_their_channels() {
        let tmp = std::env::temp_dir().join(format!("gc-sound-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&tmp);
        // 500: wine's game process; 501: a child of it with a cut name; 600: steam
        for (pid, comm, env, ppid) in [(500, "PathOfExileStea", "SteamAppId=2694490\0", 1), (501, "wine64-preloade", "", 500), (600, "steam", "", 1)] {
            let d = tmp.join(pid.to_string());
            std::fs::create_dir_all(&d).unwrap();
            std::fs::write(d.join("comm"), format!("{comm}\n")).unwrap();
            std::fs::write(d.join("environ"), env).unwrap();
            std::fs::write(d.join("stat"), format!("{pid} ({comm}) S {ppid} 0 0")).unwrap();
        }
        let game = GameAudio { processes: vec!["pathofexilesteam.exe".into()], steam_appid: Some(2_694_490) };
        let mut s = SoundSettings::default();
        s.routes.insert("mpv".into(), "music".into());
        let apps = vec![
            app(1, "wine", "wine64-preloader", 501, "sonar_media"),
            app(2, "Legcord", "electron", 700, "alsa_output.x"),
            app(3, "Brave", "brave", 800, "sonar_media"),
            app(4, "mpv", "mpv", 900, "alsa_output.x"),
            app(5, "Steam", "steam", 600, "alsa_output.x"),
        ];
        assert!(is_game(501, &game, &tmp));
        assert!(!is_game(600, &game, &tmp));
        let m = moves(&apps, &s, &game, &tmp);
        assert_eq!(m, vec![(1, "sonar_game"), (2, "sonar_chat"), (4, "sonar_music"), (5, "sonar_media")]);
        let _ = std::fs::remove_dir_all(&tmp);
    }

    #[test]
    fn programs_on_our_mic_are_noted_and_put_back() {
        let sources = r#"[{"index":50,"name":"gc_mic"},{"index":51,"name":"alsa_input.usb"}]"#;
        let rec = |i: u64, src: u64, name: &str, bin: &str| format!(r#"{{"index":{i},"source":{src},"properties":{{"application.name":"{name}","application.process.binary":"{bin}","node.name":"{name}"}}}}"#);
        let before = format!("[{},{},{},{}]", rec(1, 50, "legcord", "legcord"), rec(2, 50, "parec", "parec"), rec(3, 51, "OBS", "obs"), rec(4, 50, "legcord", "legcord"));
        let r = parse_recorders(&before, sources);
        assert_eq!(r.len(), 3, "our own parec is left out");
        assert_eq!(mic_users(&r), vec!["legcord\tlegcord".to_string()]);
        let after = format!("[{},{},{}]", rec(7, 51, "legcord", "legcord"), rec(8, 50, "legcord", "legcord"), rec(9, 51, "OBS", "obs"));
        assert_eq!(mic_strays(&parse_recorders(&after, sources), &mic_users(&r)), vec![7]);
        // Two Electron programs: only the one that recorded our mic comes back.
        let electron = format!("[{},{}]", rec(20, 50, "legcord", "electron"), rec(21, 51, "Obsidian", "electron"));
        let users = mic_users(&parse_recorders(&electron, sources));
        let fell = format!("[{},{}]", rec(22, 51, "legcord", "electron"), rec(23, 51, "Obsidian", "electron"));
        assert_eq!(mic_strays(&parse_recorders(&fell, sources), &users), vec![22]);
        assert!(has_source(sources, MIC));
        assert!(!has_source(r#"[{"index":51,"name":"alsa_input.usb"}]"#, MIC));
    }

    #[test]
    fn streams_moved_back_are_found() {
        let apps = vec![
            app(1, "legcord", "legcord", 700, "sonar_chat"),
            app(2, "legcord", "legcord", 700, "sonar_media"),
            app(3, "legcord", "legcord", 700, "sonar_chat"),
            app(4, "Brave", "brave", 800, "alsa_output.x"),
        ];
        let pinned: BTreeMap<u64, String> = [(1, "chat"), (2, "chat"), (3, "chat"), (9, "chat")].into_iter().map(|(i, k)| (i, k.to_string())).collect();
        assert_eq!(strays(&apps, &pinned), vec![(2, "sonar_chat")]);
    }

    #[test]
    fn streams_of_one_program_on_one_channel_are_one_row() {
        let chat = || "chat".to_string();
        let list = vec![
            (app(1, "legcord", "legcord", 700, "sonar_chat"), chat()),
            (app(2, "Brave", "brave", 800, "sonar_media"), "media".to_string()),
            (app(3, "legcord", "legcord", 700, "sonar_chat"), chat()),
            (app(4, "legcord", "legcord", 700, "sonar_media"), "media".to_string()),
            (app(5, "Game Companion", "game-companion", 1, "sonar_media"), "media".to_string()),
            (app(6, "game-companion-radio", "game-companion", 1, "sonar_music"), "music".to_string()),
            (app(7, "legcord", "legcord", 701, "sonar_chat"), chat()),
        ];
        let r = rows(&list);
        let got: Vec<(String, &str, Vec<u64>)> = r.iter().map(|(a, k, i)| (label(a), k.as_str(), i.clone())).collect();
        assert_eq!(
            got,
            vec![
                ("legcord".to_string(), "chat", vec![1, 3, 7]),
                ("Brave".to_string(), "media", vec![2]),
                ("legcord".to_string(), "media", vec![4]),
                ("Game Companion · Video".to_string(), "media", vec![5]),
                ("Game Companion · Radio".to_string(), "music", vec![6]),
            ]
        );
    }

    #[test]
    fn pactl_json_is_read_and_own_streams_left_alone() {
        let sinks = r#"[{"index":40,"name":"sonar_media"},{"index":41,"name":"alsa_output.usb"}]"#;
        let inputs = r#"[
          {"index":7,"sink":41,"properties":{"application.name":"Brave","application.process.binary":"brave","application.process.id":"1234","node.name":"Brave"}},
          {"index":8,"sink":41,"properties":{"application.name":"game-companion-sound","node.name":"sonar_game.out"}},
          {"index":9,"sink":40,"properties":{"application.name":"Easy Effects","node.name":"ee_soe_output_level","application.process.binary":"easyeffects"}}
        ]"#;
        let apps = parse_apps(inputs, sinks);
        assert_eq!(apps.len(), 1);
        assert_eq!(apps[0].sink, "alsa_output.usb");
        assert_eq!(apps[0].pid, 1234);
    }

    #[test]
    fn dump_gives_ids_and_mics() {
        let dump = r#"[
          {"id":31,"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"sonar_game","media.class":"Audio/Sink"}}},
          {"id":65,"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"alsa_input.usb-UR22.analog-stereo","node.description":"UR22mkII","media.class":"Audio/Source","device.id":50}}},
          {"id":70,"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"gc_mic","media.class":"Audio/Source"}}},
          {"id":2,"type":"PipeWire:Interface:Client","info":{}}
        ]"#;
        assert_eq!(node_ids(dump).get("sonar_game"), Some(&31));
        assert_eq!(microphones(dump), vec![("alsa_input.usb-UR22.analog-stereo".to_string(), "UR22mkII".to_string())]);
    }

    #[test]
    fn sonar_light_is_taken_over() {
        let tmp = std::env::temp_dir().join(format!("gc-sonar-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&tmp);
        std::fs::create_dir_all(tmp.join("presets")).unwrap();
        std::fs::write(tmp.join("presets/Mein.preset"), "# mine\n-2 3 0 0 1 99\n").unwrap();
        std::fs::write(tmp.join("presets/Flat.preset"), "1 1 1 1 1 1\n").unwrap();
        std::fs::write(tmp.join("state"), "game Mein\naux Film\nchat Nope\n").unwrap();
        std::fs::write(tmp.join("routes"), "acs.exe game\nspotify aux\nfoo bar\n").unwrap();
        let mut s = SoundSettings::default();
        assert!(take_sonar(&tmp, &mut s));
        assert_eq!(s.presets.get("Mein"), Some(&[-2.0, 3.0, 0.0, 0.0, 1.0, 12.0]));
        assert!(!s.presets.contains_key("Flat"));
        assert_eq!(s.channels["game"].preset, "Mein");
        assert_eq!(s.channels["music"].preset, "Film");
        assert_eq!(s.channels["chat"].preset, "Sprache");
        assert_eq!(s.routes.get("spotify").map(String::as_str), Some("music"));
        assert!(!s.routes.contains_key("foo"));
        let _ = std::fs::remove_dir_all(&tmp);
    }
}

/// Writes a full config (mic on `GC_SOUND_MIC`, stream mix on) to
/// `GC_SOUND_CONF`, to run it by hand: `pipewire -c <file>` against a real
/// (or headless) PipeWire.
#[cfg(test)]
#[test]
#[ignore]
fn write_config_for_bench() {
    let mut s = SoundSettings::default();
    s.mic.on = true;
    s.mic.device = std::env::var("GC_SOUND_MIC").unwrap_or_else(|_| "fake_mic".into());
    s.stream.on = true;
    // GC_SOUND_VOICES=<strength>: Clean up the others' voices on;
    // GC_SOUND_RNNOISE=<path> for a plugin somewhere else.
    let mut inst = Installed::look();
    if let Ok(strength) = std::env::var("GC_SOUND_VOICES") {
        s.voices = Voices { on: true, strength: strength.parse().unwrap_or(VOICES_STRENGTH) };
        if let Ok(rn) = std::env::var("GC_SOUND_RNNOISE") {
            inst.rnnoise_dry = has_dry_mix(std::path::Path::new(&rn));
            inst.rnnoise = Some(PathBuf::from(rn));
        }
    }
    let path = std::env::var("GC_SOUND_CONF").expect("GC_SOUND_CONF");
    std::fs::write(path, config(&s, &inst)).unwrap();
    if let Ok(front) = std::env::var("GC_SOUND_FRONT") {
        std::fs::write(front, front_config(&s)).unwrap();
    }
}
