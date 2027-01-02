//! Twitch and YouTube for the Streams panel, moved over from the Clicktrough
//! meter's Streams plugin (meter patches 0047, 0059 to 0061, 0068) with the
//! same reach: Twitch's public API (fixed queries, the client id its own web
//! page uses; the user's twitch.tv token only for the followed channels, to
//! Twitch alone), YouTube's channel feeds, YouTube's search through the
//! user's yt-dlp, FreeTube's subscriptions file (read only), and Twitch
//! through the user's Streamlink. Requests go through the user's curl.

use std::io::{BufRead, BufReader, Write};
use std::os::fd::IntoRawFd;
use std::path::PathBuf;
use std::process::{Child, Command, Stdio};
use std::sync::{Mutex, OnceLock};
use std::time::{Duration, Instant};

use serde::{Deserialize, Serialize};
use serde_json::{json, Value};

const TWITCH_GQL: &str = "https://gql.twitch.tv/gql";
/// The client id Twitch's own web page uses, as other players do.
const TWITCH_CLIENT_ID: &str = "kimne78kx3ncx6brgo4mv6wki5h1ko";
const USER: &str = "id login displayName profileImageURL(width: 70) \
    stream { title viewersCount createdAt previewImageURL(width: 320, height: 180) game { displayName } }";
const STREAM: &str = "title viewersCount createdAt previewImageURL(width: 320, height: 180) game { displayName } \
    broadcaster { login displayName profileImageURL(width: 70) }";
/// A stream with its kind (live or rerun) and language, for the filters
/// (asked only while a filter is on; plain `STREAM` if Twitch refuses it).
const STREAM_MORE: &str = "type title viewersCount createdAt previewImageURL(width: 320, height: 180) game { displayName } \
    broadcaster { login displayName profileImageURL(width: 70) broadcastSettings { language } }";
const CATEGORY: &str = "name displayName viewersCount boxArtURL(width: 144, height: 192)";

pub fn valid_login(login: &str) -> bool {
    !login.is_empty() && login.len() <= 25 && login.chars().all(|c| c.is_ascii_alphanumeric() || c == '_')
}

pub fn valid_video_id(id: &str) -> bool {
    id.len() == 11 && id.chars().all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
}

/// Whether eleven id characters typed alone are an id rather than a word:
/// a digit, `-` or `_` and both small and capital letters. Real ids are
/// random, so nearly all have that; a typed word or name almost never does.
/// An id without it is still found by searching for it.
fn looks_like_bare_id(t: &str) -> bool {
    t.chars().any(|c| c.is_ascii_digit() || c == '-' || c == '_')
        && t.chars().any(|c| c.is_ascii_lowercase())
        && t.chars().any(|c| c.is_ascii_uppercase())
}

/// A Twitch past broadcast's number.
pub fn valid_vod(id: &str) -> bool {
    !id.is_empty() && id.len() <= 20 && id.chars().all(|c| c.is_ascii_digit())
}

/// A Twitch clip's name (its slug).
pub fn valid_clip(id: &str) -> bool {
    !id.is_empty() && id.len() <= 100 && id.chars().all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
}

/// A YouTube channel id: `UC` and 22 more.
pub fn valid_channel_id(id: &str) -> bool {
    id.len() == 24 && id.starts_with("UC") && id.chars().all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
}

/// A channel id as YouTube's feeds now give it at their top: without its
/// "UC" (MN, 0.8.40: "Go to channel" said "not a YouTube channel"). Gives
/// the full id, or the text as it was.
pub fn full_channel_id(id: &str) -> String {
    let id = id.trim();
    if !valid_channel_id(id) && id.len() == 22 && id.chars().all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_') {
        format!("UC{id}")
    } else {
        id.to_string()
    }
}

/// The address mpv plays: a Twitch channel's page or a YouTube video's.
pub fn stream_url(kind: &str, id: &str) -> Result<String, String> {
    match kind {
        "twitch" if valid_login(id) => Ok(format!("https://www.twitch.tv/{}", id.to_ascii_lowercase())),
        "youtube" if valid_video_id(id) => Ok(format!("https://www.youtube.com/watch?v={id}")),
        "twitchvod" if valid_vod(id) => Ok(format!("https://www.twitch.tv/videos/{id}")),
        "twitchclip" if valid_clip(id) => Ok(format!("https://clips.twitch.tv/{id}")),
        "twitch" | "youtube" | "twitchvod" | "twitchclip" => Err("not a channel or video".into()),
        _ => Err("only Twitch and YouTube play here".into()),
    }
}

/// A link to share (MN, 2026-12-30: "einen link zum teilen"): the video's
/// or channel's own page, put on the clipboard only, never fetched here.
/// `at` (seconds, 0 for none) starts it there where the site allows it:
/// YouTube and Twitch recordings, not a live channel or a clip. Empty for
/// anything else (Jellyfin is home network only, a file is local).
pub fn share_link(kind: &str, id: &str, at: f64) -> String {
    let Ok(url) = stream_url(kind, id) else { return String::new() };
    let secs = if at.is_finite() && at >= 1.0 { at.floor() as u64 } else { 0 };
    match kind {
        "youtube" if secs > 0 => format!("{url}&t={secs}s"),
        "twitchvod" if secs > 0 => format!("{url}?t={}h{}m{}s", secs / 3600, secs / 60 % 60, secs % 60),
        _ => url,
    }
}

/// yt-dlp's format for a quality: the best up to that height, or sound only.
pub fn ytdl_format(quality: &str) -> String {
    match quality {
        "audio" => "bestaudio/best".to_string(),
        "best" => "bestvideo+bestaudio/best".to_string(),
        q => match q.parse::<u32>() {
            Ok(h) if (144..=2160).contains(&h) => format!("bestvideo[height<=?{h}]+bestaudio/best[height<=?{h}]/best"),
            _ => "bestvideo[height<=?1080]+bestaudio/best".to_string(),
        },
    }
}

/// A YouTube video id out of what was pasted into the search (a link or the
/// id itself). A bare id counts only when it looks like one: any word of
/// eleven letters ("stormweaver") is a valid id too, and the search must
/// search for it, not play it (MN, 2026-12-15).
pub fn video_id_of(text: &str) -> Option<String> {
    let t = text.trim();
    if valid_video_id(t) {
        return looks_like_bare_id(t).then(|| t.to_string());
    }
    let rest = t.strip_prefix("https://").or_else(|| t.strip_prefix("http://"))?;
    let rest = ["www.", "m.", "music."].iter().find_map(|p| rest.strip_prefix(p)).unwrap_or(rest);
    let id = if let Some(r) = rest.strip_prefix("youtu.be/") {
        r.split(['?', '&', '#', '/']).next()?
    } else if let Some(r) = rest.strip_prefix("youtube-nocookie.com/embed/") {
        r.split(['?', '&', '#', '/']).next()?
    } else {
        let r = rest.strip_prefix("youtube.com/")?;
        match r.strip_prefix("watch?") {
            Some(q) => q.split(['&', '#']).find_map(|p| p.strip_prefix("v="))?,
            None => ["shorts/", "live/", "embed/"].iter().find_map(|p| r.strip_prefix(p))?.split(['?', '&', '#', '/']).next()?,
        }
    };
    valid_video_id(id).then(|| id.to_string())
}

/// A page cursor Twitch gave (opaque, kept short and plain).
pub fn valid_cursor(c: &str) -> bool {
    // Written into the query as a string: no quote or backslash.
    !c.is_empty() && c.len() <= 500 && c.chars().all(|c| c.is_ascii_graphic() && c != '"' && c != '\\')
}

/// Twitch's query for a list.
pub fn twitch_query(kind: &str, arg: &Value) -> Result<Value, String> {
    twitch_query_after(kind, arg, None)
}

/// Where the next page of a list starts: the last entry's cursor while
/// Twitch says there is more (`/game/streams`, `/streams`, `/games`,
/// `/user/videos` or `/user/clips`).
pub fn next_cursor(data: &Value, at: &str) -> Option<String> {
    let conn = data.pointer(at)?;
    if conn.pointer("/pageInfo/hasNextPage").and_then(Value::as_bool) == Some(false) {
        return None;
    }
    let c = conn.get("edges")?.as_array()?.last()?.get("cursor")?.as_str()?;
    valid_cursor(c).then(|| c.to_string())
}

/// Twitch's own directory query for All live (its web page's
/// `BrowsePage_Popular`, as other players ask it). Twitch pages All live
/// only this way: the written-out `streams(after: …)` query brought the
/// same 30 for every cursor and length (MN's 0.8.2 and 0.8.6). Its id
/// changes with Twitch's site, so the known ones are tried in turn.
pub const BROWSE_POPULAR: [&str; 3] = [
    "fb60a7f9b2fe8f9c9a080f41585bd4564bea9d3030f4d7cb8ab7f9e99b1cee67",
    "97fed6737c9ef90e8552fb7d02bf4e5d20da0af3cad2a5492d9c93f94e95c29e",
    "19cd6b171185fa3937c4fd6f80363a7a38a7dc269c43eb205732159bc932cb01",
];

/// The `BrowsePage_Popular` request with id `hash`: most watched first,
/// from `after` on, `first` streams (30 by default).
pub fn twitch_browse_query(hash: &str, after: Option<&str>, first: Option<usize>) -> Value {
    let mut variables = json!({
        "imageWidth": 50,
        "limit": first.map_or(30, |f| f.clamp(1, TWITCH_LONGEST)),
        "platformType": "all",
        "options": {
            "sort": "VIEWER_COUNT",
            "freeformTags": null,
            "tags": [],
            "recommendationsContext": { "platform": "web" },
            "requestID": "JIRA-VXP-2397",
            "includeRestricted": ["SUB_ONLY_LIVE"],
        },
        "sortTypeIsRecency": false,
        "includeIsDJ": true,
        "includeCostreaming": true,
    });
    if let Some(c) = after.filter(|c| valid_cursor(c)) {
        variables["cursor"] = json!(c);
    }
    json!({
        "operationName": "BrowsePage_Popular",
        "variables": variables,
        "extensions": { "persistedQuery": { "version": 1, "sha256Hash": hash } },
    })
}

/// Whether an answer to the directory query is a list of streams (not
/// "PersistedQueryNotFound" or another refusal).
pub fn browse_answered(data: &Value) -> bool {
    data.get("_errors").is_none() && data.pointer("/streams/edges").is_some_and(Value::is_array)
}

/// All live through Twitch's directory query: the id that answered last
/// first, then the others. None when none answers (the written-out query
/// is asked then).
pub fn twitch_browse(after: Option<&str>, first: Option<usize>) -> Result<Value, String> {
    static WORKS: std::sync::atomic::AtomicUsize = std::sync::atomic::AtomicUsize::new(0);
    let start = WORKS.load(std::sync::atomic::Ordering::Relaxed);
    let mut why = String::from("no answer");
    for i in 0..BROWSE_POPULAR.len() {
        let at = (start + i) % BROWSE_POPULAR.len();
        match twitch(&twitch_browse_query(BROWSE_POPULAR[at], after, first), None) {
            Ok(data) if browse_answered(&data) => {
                WORKS.store(at, std::sync::atomic::Ordering::Relaxed);
                return Ok(data);
            }
            // A refused id ("PersistedQueryNotFound", a missing variable): the next.
            Ok(data) => why = data["_errors"][0].as_str().unwrap_or("no streams in its answer").to_string(),
            Err(e) => why = e,
        }
    }
    Err(why)
}

/// More of All live without a page cursor (Twitch went on sending the
/// first 30 for every cursor, MN's 0.8.12): the most watched streams of the
/// next `SWEEP` most watched categories, asked in one request.
pub const SWEEP: usize = 6;

/// The categories swept at most, `SWEEP` a page.
pub const SWEEP_LONGEST: usize = 60;

/// The request for the streams of these categories (by name), each its
/// own alias `c0`, `c1`…; `more` asks the stream's kind and language too.
pub fn twitch_sweep_query(names: &[String], more: bool) -> Result<Value, String> {
    let names: Vec<&str> = names.iter().map(|n| n.trim()).filter(|n| !n.is_empty() && n.len() <= 100).take(SWEEP).collect();
    if names.is_empty() {
        return Err("no categories".into());
    }
    let fields = if more { STREAM_MORE } else { STREAM };
    let decl: Vec<String> = (0..names.len()).map(|i| format!("$g{i}: String!")).collect();
    let body: Vec<String> = (0..names.len())
        .map(|i| format!("c{i}: game(name: $g{i}) {{ streams(first: 30) {{ edges {{ node {{ {fields} }} }} }} }}"))
        .collect();
    let mut variables = serde_json::Map::new();
    for (i, n) in names.iter().enumerate() {
        variables.insert(format!("g{i}"), json!(n));
    }
    Ok(json!({ "query": format!("query({}) {{ {} }}", decl.join(", "), body.join(" ")), "variables": variables }))
}

/// The streams of a sweep's answer, each once, most watched first.
pub fn sweep_cards(data: &Value) -> Vec<Value> {
    let mut out: Vec<Value> = Vec::new();
    for (key, game) in data.as_object().into_iter().flatten() {
        if !key.starts_with('c') || !game.is_object() {
            continue;
        }
        for c in twitch_cards(&json!({ "game": game })) {
            if !out.iter().any(|o| o["login"] == c["login"]) {
                out.push(c);
            }
        }
    }
    out.sort_by(|a, b| b["viewers"].as_u64().cmp(&a["viewers"].as_u64()));
    out
}

/// Twitch's query for a list, from a page cursor on (live lists,
/// categories, past broadcasts and clips page; the others ignore it).
pub fn twitch_query_after(kind: &str, arg: &Value, after: Option<&str>) -> Result<Value, String> {
    twitch_query_page(kind, arg, after, None)
}

/// The most a longer list asks Twitch for at once.
pub const TWITCH_LONGEST: usize = 100;

/// As `twitch_query_after`; `first` asks the live lists and categories for
/// that many at once (from the top, when Twitch sends the first page again
/// for a cursor: MN's 0.7.7 showed it doing so).
pub fn twitch_query_page(kind: &str, arg: &Value, after: Option<&str>, first: Option<usize>) -> Result<Value, String> {
    let after = after.filter(|c| valid_cursor(c));
    let n = |default: usize| first.map_or(default, |f| f.clamp(1, TWITCH_LONGEST));
    // The first page asks exactly as before; later pages write the cursor
    // in as a string (Twitch refused it as a typed variable).
    let from = after.map(|c| format!(", after: \"{c}\"")).unwrap_or_default();
    match kind {
        "search" => {
            let text = arg.as_str().map(str::trim).filter(|t| !t.is_empty() && t.len() <= 100).ok_or("no search words")?;
            Ok(json!({
                "query": format!("query($q: String!) {{ searchFor(userQuery: $q, platform: \"web\") {{ channels {{ items {{ {USER} }} }} }} }}"),
                "variables": { "q": text },
            }))
        }
        "user" => {
            let login = arg.as_str().map(str::trim).filter(|l| valid_login(l)).ok_or("not a channel name")?;
            Ok(json!({
                "query": format!("query($l: String!) {{ user(login: $l) {{ {USER} }} }}"),
                "variables": { "l": login.to_ascii_lowercase() },
            }))
        }
        "channels" => {
            let logins: Vec<String> = arg
                .as_array()
                .ok_or("no channels")?
                .iter()
                .filter_map(Value::as_str)
                .filter(|l| valid_login(l))
                .map(str::to_ascii_lowercase)
                .take(100)
                .collect();
            Ok(json!({
                "query": format!("query($l: [String!]) {{ users(logins: $l) {{ {USER} }} }}"),
                "variables": { "l": logins },
            }))
        }
        "live" | "liveMore" | "liveSorted" | "liveMoreSorted" => {
            let fields = if kind.starts_with("liveMore") { STREAM_MORE } else { STREAM };
            // Sorted by viewers as Twitch's own directory asks: unsorted,
            // Twitch's All live sent the same 30 for every cursor and length
            // (MN's 0.8.2).
            let sort = if kind.ends_with("Sorted") { ", options: { sort: VIEWER_COUNT }" } else { "" };
            let page = format!("edges {{ cursor node {{ {fields} }} }} pageInfo {{ hasNextPage }}");
            match arg.as_str().map(str::trim).filter(|g| !g.is_empty()) {
                Some(game) if game.len() <= 100 => Ok(json!({
                    "query": format!("query($g: String!) {{ game(name: $g) {{ streams(first: {}{from}{sort}) {{ {page} }} }} }}", n(30)),
                    "variables": { "g": game },
                })),
                Some(_) => Err("not a game".into()),
                None => Ok(json!({ "query": format!("query {{ streams(first: {}{from}{sort}) {{ {page} }} }}", n(30)) })),
            }
        }
        // The most watched categories (Twitch's directory).
        "categories" => Ok(json!({ "query": format!("query {{ games(first: {}{from}) {{ edges {{ cursor node {{ {CATEGORY} }} }} pageInfo {{ hasNextPage }} }} }}", n(40)) })),
        "searchCategories" => {
            let text = arg.as_str().map(str::trim).filter(|t| !t.is_empty() && t.len() <= 100).ok_or("no search words")?;
            Ok(json!({
                "query": format!("query($q: String!) {{ searchFor(userQuery: $q, platform: \"web\") {{ games {{ items {{ {CATEGORY} }} }} }} }}"),
                "variables": { "q": text },
            }))
        }
        // A channel's past broadcasts, newest first.
        "videos" => {
            let login = arg.as_str().map(str::trim).filter(|l| valid_login(l)).ok_or("not a channel name")?;
            Ok(json!({
                "query": format!("query($l: String!) {{ user(login: $l) {{ videos(first: 30{from}, sort: TIME) {{ edges {{ cursor node {{ id title lengthSeconds publishedAt viewCount previewThumbnailURL(width: 320, height: 180) game {{ displayName }} }} }} pageInfo {{ hasNextPage }} }} }} }}"),
                "variables": { "l": login.to_ascii_lowercase() },
            }))
        }
        // A channel's most watched clips of the last month.
        "clips" => {
            let login = arg.as_str().map(str::trim).filter(|l| valid_login(l)).ok_or("not a channel name")?;
            Ok(json!({
                "query": format!("query($l: String!) {{ user(login: $l) {{ clips(first: 30{from}, criteria: {{ period: LAST_MONTH, sort: VIEWS_DESC }}) {{ edges {{ cursor node {{ slug title durationSeconds viewCount createdAt thumbnailURL }} }} pageInfo {{ hasNextPage }} }} }} }}"),
                "variables": { "l": login.to_ascii_lowercase() },
            }))
        }
        // The signed-in user's followed channels that are live (only
        // `sort: RELEVANCE` answers).
        "followedLive" => Ok(json!({
            "query": format!("query {{ currentUser {{ followedLiveUsers(first: 100, sort: RELEVANCE) {{ edges {{ node {{ {USER} }} }} }} }} }}"),
        })),
        // All followed channels, by id: twitch.tv's own query for its
        // following page (the raw `follows` field says "service error"), as
        // the meter's patch 0068 asks it.
        "followedIds" => {
            let cursor = arg.as_str().filter(|c| c.len() <= 200 && c.chars().all(|c| c.is_ascii_graphic()));
            Ok(json!({
                "operationName": "ChannelFollows",
                "variables": { "limit": 100, "order": "DESC", "cursor": cursor },
                "extensions": { "persistedQuery": { "version": 1, "sha256Hash": "eecf815273d3d949e5cf0085cc5084cd8a1b5b7b6f7990cf43cb0beadf546907" } },
            }))
        }
        // Channels by their ids (at most 100), live or not.
        "ids" => {
            let ids: Vec<String> = arg
                .as_array()
                .ok_or("no channels")?
                .iter()
                .filter_map(Value::as_str)
                .filter(|i| !i.is_empty() && i.len() <= 20 && i.chars().all(|c| c.is_ascii_digit()))
                .map(str::to_string)
                .take(100)
                .collect();
            Ok(json!({
                "query": format!("query($i: [ID!]) {{ users(ids: $i) {{ {USER} }} }}"),
                "variables": { "i": ids },
            }))
        }
        _ => Err("unknown Twitch query".into()),
    }
}

/// One channel or stream of Twitch's answer, as the panel lists it.
fn twitch_card(user: &Value, stream: Option<&Value>) -> Option<Value> {
    let login = user.get("login")?.as_str()?;
    let stream = stream.filter(|s| s.is_object());
    let s = |k: &str| stream.and_then(|s| s.get(k));
    Some(json!({
        "login": login,
        "name": user.get("displayName").and_then(Value::as_str).unwrap_or(login),
        "avatar": user.get("profileImageURL").and_then(Value::as_str).unwrap_or(""),
        "live": stream.is_some(),
        "title": s("title").and_then(Value::as_str).unwrap_or(""),
        "viewers": s("viewersCount").and_then(Value::as_u64).unwrap_or(0),
        "since": s("createdAt").and_then(Value::as_str).unwrap_or(""),
        "picture": s("previewImageURL").and_then(Value::as_str).unwrap_or(""),
        "game": s("game").and_then(|g| g.get("displayName")).and_then(Value::as_str).unwrap_or(""),
        "rerun": s("type").and_then(Value::as_str).is_some_and(|t| t.eq_ignore_ascii_case("rerun")),
        "language": user.pointer("/broadcastSettings/language").and_then(Value::as_str).unwrap_or("").to_ascii_lowercase(),
    }))
}

/// Twitch's categories as cards: `{name, title, viewers, picture}`, most
/// watched first.
pub fn twitch_categories(data: &Value) -> Vec<Value> {
    let mut nodes: Vec<&Value> = Vec::new();
    if let Some(edges) = data.pointer("/games/edges").and_then(Value::as_array) {
        nodes.extend(edges.iter().filter_map(|e| e.get("node")));
    }
    if let Some(items) = data.pointer("/searchFor/games/items").and_then(Value::as_array) {
        nodes.extend(items);
    }
    let mut out: Vec<Value> = nodes
        .into_iter()
        .filter_map(|n| {
            let name = n.get("name").and_then(Value::as_str).filter(|s| !s.is_empty())?;
            Some(json!({
                "name": name,
                "title": n.get("displayName").and_then(Value::as_str).unwrap_or(name),
                "viewers": n.get("viewersCount").and_then(Value::as_u64).unwrap_or(0),
                "picture": n.get("boxArtURL").and_then(Value::as_str).unwrap_or(""),
            }))
        })
        .collect();
    if data.get("games").is_some() {
        out.sort_by(|a, b| b["viewers"].as_u64().cmp(&a["viewers"].as_u64()));
    }
    out
}

/// A channel's past broadcasts and clips as list entries: `{kind ("vod" or
/// "clip"), id, title, length, published, views, picture, game}`.
pub fn twitch_recordings(data: &Value) -> Vec<Value> {
    let mut out = Vec::new();
    for n in data.pointer("/user/videos/edges").and_then(Value::as_array).into_iter().flatten().filter_map(|e| e.get("node")) {
        let Some(id) = n.get("id").and_then(Value::as_str).filter(|i| valid_vod(i)) else { continue };
        out.push(json!({
            "kind": "vod",
            "id": id,
            "title": n.get("title").and_then(Value::as_str).unwrap_or(""),
            "length": n.get("lengthSeconds").and_then(Value::as_f64).unwrap_or(0.0),
            "published": n.get("publishedAt").and_then(Value::as_str).unwrap_or(""),
            "views": n.get("viewCount").and_then(Value::as_u64).unwrap_or(0),
            "picture": n.get("previewThumbnailURL").and_then(Value::as_str).unwrap_or(""),
            "game": n.pointer("/game/displayName").and_then(Value::as_str).unwrap_or(""),
        }));
    }
    for n in data.pointer("/user/clips/edges").and_then(Value::as_array).into_iter().flatten().filter_map(|e| e.get("node")) {
        let Some(id) = n.get("slug").and_then(Value::as_str).filter(|i| valid_clip(i)) else { continue };
        out.push(json!({
            "kind": "clip",
            "id": id,
            "title": n.get("title").and_then(Value::as_str).unwrap_or(""),
            "length": n.get("durationSeconds").and_then(Value::as_f64).unwrap_or(0.0),
            "published": n.get("createdAt").and_then(Value::as_str).unwrap_or(""),
            "views": n.get("viewCount").and_then(Value::as_u64).unwrap_or(0),
            "picture": n.get("thumbnailURL").and_then(Value::as_str).unwrap_or(""),
            "game": "",
        }));
    }
    out
}

/// Twitch's answer (`data`) as cards: live ones first, by viewers.
pub fn twitch_cards(data: &Value) -> Vec<Value> {
    let mut cards: Vec<Value> = Vec::new();
    let mut users: Vec<&Value> = Vec::new();
    if let Some(edges) = data.pointer("/game/streams/edges").or_else(|| data.pointer("/streams/edges")).and_then(Value::as_array) {
        for node in edges.iter().filter_map(|e| e.get("node")) {
            if let Some(card) = node.get("broadcaster").and_then(|b| twitch_card(b, Some(node))) {
                cards.push(card);
            }
        }
    }
    if let Some(items) = data.pointer("/searchFor/channels/items").and_then(Value::as_array) {
        users.extend(items);
    }
    if let Some(list) = data.get("users").and_then(Value::as_array) {
        users.extend(list);
    }
    if let Some(user) = data.get("user").filter(|u| u.is_object()) {
        users.push(user);
    }
    if let Some(edges) = data.pointer("/currentUser/followedLiveUsers/edges").and_then(Value::as_array) {
        users.extend(edges.iter().filter_map(|e| e.get("node")));
    }
    for user in users {
        if let Some(card) = twitch_card(user, user.get("stream")) {
            if !cards.iter().any(|c| c["login"] == card["login"]) {
                cards.push(card);
            }
        }
    }
    cards.sort_by(|a, b| {
        b["live"].as_bool().cmp(&a["live"].as_bool()).then(b["viewers"].as_u64().cmp(&a["viewers"].as_u64()))
    });
    cards
}

/// The followed channels' ids of ChannelFollows' pages, each once.
pub fn followed_ids(pages: &[Value]) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    for p in pages {
        let Some(edges) = p.pointer("/user/follows/edges").and_then(Value::as_array) else { continue };
        for id in edges.iter().filter_map(|e| e.pointer("/node/id")).filter_map(Value::as_str) {
            if !out.iter().any(|x| x == id) {
                out.push(id.to_string());
            }
        }
    }
    out
}

/// Where ChannelFollows goes on: the last edge's cursor, when there is more.
pub fn followed_page_cursor(page: &Value) -> Option<String> {
    let follows = page.pointer("/user/follows")?;
    if !follows.pointer("/pageInfo/hasNextPage").and_then(Value::as_bool).unwrap_or(false) {
        return None;
    }
    follows.get("edges")?.as_array()?.last()?.get("cursor")?.as_str().filter(|c| !c.is_empty()).map(str::to_string)
}

/// Every channel the signed-in user follows: the live ones (with their
/// stream), then all followed by id (up to 1000), merged into cards, live
/// first. One ask Twitch refuses leaves the others; nothing at all with a
/// refusal says why.
pub fn twitch_followed(token: &str) -> Result<Vec<Value>, String> {
    let mut errors: Vec<String> = Vec::new();
    let keep = |r: Result<Value, String>, errors: &mut Vec<String>| match r {
        Ok(a) => {
            for e in a.get("_errors").and_then(Value::as_array).into_iter().flatten().filter_map(Value::as_str) {
                errors.push(e.to_string());
            }
            Some(a)
        }
        Err(e) => {
            errors.push(e);
            None
        }
    };
    let mut cards: Vec<Value> = Vec::new();
    let add = |data: &Value, cards: &mut Vec<Value>| {
        for c in twitch_cards(data) {
            if !cards.iter().any(|x| x["login"] == c["login"]) {
                cards.push(c);
            }
        }
    };
    if let Some(a) = keep(twitch(&twitch_query("followedLive", &Value::Null)?, Some(token)), &mut errors) {
        add(&a, &mut cards);
    }
    let mut pages = Vec::new();
    let mut cursor = Value::Null;
    for _ in 0..10 {
        let Some(page) = keep(twitch(&twitch_query("followedIds", &cursor)?, Some(token)), &mut errors) else { break };
        let next = followed_page_cursor(&page);
        pages.push(page);
        match next {
            Some(c) => cursor = json!(c),
            None => break,
        }
    }
    for chunk in followed_ids(&pages).chunks(100) {
        if let Some(a) = keep(twitch(&twitch_query("ids", &json!(chunk))?, None), &mut errors) {
            add(&a, &mut cards);
        }
    }
    if cards.is_empty() && !errors.is_empty() {
        errors.dedup();
        return Err(errors.join("; ").chars().take(300).collect());
    }
    cards.sort_by(|a, b| {
        b["live"].as_bool().cmp(&a["live"].as_bool()).then(b["viewers"].as_u64().cmp(&a["viewers"].as_u64()))
    });
    Ok(cards)
}

/// yt-dlp's search answer, cut to what a list shows.
pub fn search_entries(all: &Value) -> Vec<Value> {
    let entries = all.get("entries").and_then(Value::as_array).cloned().unwrap_or_default();
    entries
        .iter()
        .filter_map(|e| {
            let id = e.get("id")?.as_str()?;
            if !valid_video_id(id) {
                return None;
            }
            Some(json!({
                "id": id,
                "title": e.get("title").and_then(Value::as_str).unwrap_or(""),
                "channel": e.get("channel").or_else(|| e.get("uploader")).and_then(Value::as_str).unwrap_or(""),
                "channelId": e.get("channel_id").and_then(Value::as_str).unwrap_or(""),
                "duration": e.get("duration").and_then(Value::as_f64).unwrap_or(0.0),
                "views": e.get("view_count").and_then(Value::as_u64).unwrap_or(0),
                "live": e.get("live_status").and_then(Value::as_str) == Some("is_live"),
                // A stream or premiere still to come: no length yet.
                "upcoming": e.get("live_status").and_then(Value::as_str) == Some("is_upcoming"),
                // When a stream to come starts (seconds since 1970, 0 unknown).
                "starts": e.get("release_timestamp").and_then(Value::as_u64).unwrap_or(0),
                "short": e.get("url").and_then(Value::as_str).is_some_and(|u| u.contains("/shorts/")),
                // yt-dlp's rough date from YouTube's "3 days ago" (English
                // only; `approximate_date`).
                "published": e.get("timestamp").and_then(Value::as_u64).and_then(|t| crate::library::iso_of_ms(t * 1000)).unwrap_or_default(),
                "rough": e.get("timestamp").and_then(Value::as_u64).is_some(),
                "picture": format!("https://i.ytimg.com/vi/{id}/mqdefault.jpg"),
            }))
        })
        .collect()
}

/// Search words for a URL's query.
pub fn query_encode(text: &str) -> String {
    let mut out = String::new();
    for b in text.bytes() {
        match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~' => out.push(b as char),
            b' ' => out.push('+'),
            _ => out.push_str(&format!("%{b:02X}")),
        }
    }
    out
}

/// YouTube's search filter (the results page's `sp`): sort ("relevance",
/// "date", "views"), uploaded ("any", "hour", "today", "week", "month",
/// "year") and length ("any", "short" under 4 minutes, "medium" 4 to 20,
/// "long" over 20). Videos only.
pub fn search_param(sort: &str, date: &str, length: &str) -> String {
    let mut bytes: Vec<u8> = Vec::new();
    match sort {
        "date" => bytes.extend([0x08, 2]),
        "views" => bytes.extend([0x08, 3]),
        _ => {}
    }
    let mut filter: Vec<u8> = Vec::new();
    let d = match date {
        "hour" => 1,
        "today" => 2,
        "week" => 3,
        "month" => 4,
        "year" => 5,
        _ => 0,
    };
    if d > 0 {
        filter.extend([0x08, d]);
    }
    filter.extend([0x10, 1]);
    let l = match length {
        "short" => 1,
        "long" => 2,
        "medium" => 3,
        _ => 0,
    };
    if l > 0 {
        filter.extend([0x18, l]);
    }
    bytes.push(0x12);
    bytes.push(filter.len() as u8);
    bytes.extend(filter);
    query_encode(&base64(&bytes))
}

fn base64(bytes: &[u8]) -> String {
    const T: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::new();
    for c in bytes.chunks(3) {
        let n = (u32::from(c[0]) << 16) | (u32::from(*c.get(1).unwrap_or(&0)) << 8) | u32::from(*c.get(2).unwrap_or(&0));
        for i in 0..4 {
            if i <= c.len() {
                out.push(T[(n >> (18 - 6 * i) & 63) as usize] as char);
            } else {
                out.push('=');
            }
        }
    }
    out
}

/// The video languages one can choose (YouTube's own codes), with the word
/// that makes a search find videos in that language ("" none needed).
pub const VIDEO_LANGUAGES: [(&str, &str); 8] =
    [("de", "deutsch"), ("tr", "türkçe"), ("en", ""), ("fr", "français"), ("it", "italiano"), ("es", "español"), ("nl", "nederlands"), ("pl", "po polsku")];

pub fn valid_language(l: &str) -> bool {
    VIDEO_LANGUAGES.iter().any(|(c, _)| *c == l)
}

/// The languages chosen by default: the desktop's, if it is one of them.
pub fn system_languages() -> Vec<String> {
    let lang = ["LC_ALL", "LC_MESSAGES", "LANG"].iter().filter_map(|k| std::env::var(k).ok()).find(|v| !v.is_empty()).unwrap_or_default();
    let code: String = lang.chars().take_while(|c| c.is_ascii_alphabetic()).collect::<String>().to_ascii_lowercase();
    if valid_language(&code) { vec![code] } else { Vec::new() }
}

/// YouTube's search with a filter (`sp`, "" for none): the first `count`;
/// `lang` ("" none) asks YouTube in that language (yt-dlp's `lang`), which
/// leans the results towards it.
pub fn youtube_search_with(text: &str, sp: &str, count: usize, lang: &str) -> Result<Vec<Value>, String> {
    youtube_search_range(text, sp, 1, count, lang)
}

/// YouTube's search, results `first` to `last` (from 1; a later page).
pub fn youtube_search_range(text: &str, sp: &str, first: usize, last: usize, lang: &str) -> Result<Vec<Value>, String> {
    let (first, last) = (first.max(1), last.clamp(1, 600));
    if first > last {
        return Ok(Vec::new());
    }
    let list = search_entries(&youtube_results(text, sp, first, last, lang)?);
    // Their lengths (and streams' states) are kept for good.
    crate::yt_lengths::learn(&list);
    Ok(list)
}

/// yt-dlp's whole answer for a search's results `first` to `last`.
fn youtube_results(text: &str, sp: &str, first: usize, last: usize, lang: &str) -> Result<Value, String> {
    let count = last;
    let text = text.trim().replace(['\n', '\r'], " ");
    if text.is_empty() || text.len() > 100 {
        return Err("no search words".into());
    }
    if !sp.chars().all(|c| c.is_ascii_alphanumeric() || c == '%') {
        return Err("not a search filter".into());
    }
    let target = if sp.is_empty() {
        format!("ytsearch{count}:{text}")
    } else {
        format!("https://www.youtube.com/results?search_query={}&sp={sp}", query_encode(&text))
    };
    let mut cmd = ytdlp();
    cmd.args(["--no-warnings", "--flat-playlist", "--playlist-items", &format!("{first}-{last}"), "--dump-single-json"]);
    cmd.args(["--extractor-args", "youtubetab:approximate_date"]);
    if valid_language(lang) && lang != "en" {
        cmd.args(["--extractor-args", &format!("youtube:lang={lang}")]);
    }
    let out = run_with_timeout(
        cmd.arg("--").arg(&target),
        Duration::from_secs(40),
    )
    .map_err(|e| if e.contains("No such file") { "yt-dlp is not installed (sudo pacman -S yt-dlp)".into() } else { e })?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        return Err(err.lines().rev().find(|l| !l.trim().is_empty()).unwrap_or("yt-dlp failed").chars().take(300).collect());
    }
    serde_json::from_slice(&out.stdout).map_err(|e| e.to_string())
}

/// A name for comparing: lower case, without accents, marks and signs, and
/// Turkish "ı" as "i", so "ender balkir" is "Ender Balkır" (MN, 2027-01-02:
/// no Turkish keyboard). Words stay apart by one space.
pub fn plain_name(text: &str) -> String {
    let mut out = String::new();
    for c in text.to_lowercase().chars() {
        let plain = match c {
            'à'..='å' | 'ā' | 'ă' | 'ą' => "a",
            'æ' => "ae",
            'ç' | 'ć' | 'č' => "c",
            'ď' | 'đ' => "d",
            'è'..='ë' | 'ē' | 'ė' | 'ę' | 'ě' => "e",
            'ğ' => "g",
            'ì'..='ï' | 'ī' | 'ı' => "i",
            'ł' => "l",
            'ñ' | 'ń' | 'ň' => "n",
            'ò'..='ö' | 'ø' | 'ō' | 'ő' => "o",
            'œ' => "oe",
            'ř' => "r",
            'ś' | 'ş' | 'š' | 'ș' => "s",
            'ß' => "ss",
            'ť' | 'ţ' | 'ț' => "t",
            'ù'..='ü' | 'ū' | 'ů' | 'ű' => "u",
            'ý' | 'ÿ' => "y",
            'ź' | 'ż' | 'ž' => "z",
            // Marks written on their own ("İ" in lower case is i and a dot),
            // and apostrophes inside a word.
            '\u{0300}'..='\u{036f}' | '\'' | '’' => "",
            c if c.is_alphanumeric() => {
                out.push(c);
                continue;
            }
            _ => " ",
        };
        out.push_str(plain);
    }
    out.split_whitespace().collect::<Vec<_>>().join(" ")
}

/// How well a channel's name fits the search words (0 best; None not):
/// the same name, a name beginning with them, one with all of them, or a
/// name of several words inside a longer search ("ender balkir halay").
fn channel_fit(search: &str, name: &str) -> Option<u8> {
    let (s, n) = (plain_name(search), plain_name(name));
    if s.is_empty() || n.is_empty() {
        return None;
    }
    if s.replace(' ', "") == n.replace(' ', "") {
        return Some(0);
    }
    if format!("{n} ").starts_with(&format!("{s} ")) {
        return Some(1);
    }
    if s.split(' ').all(|w| n.split(' ').any(|x| x == w)) {
        return Some(2);
    }
    (n.contains(' ') && format!(" {s} ").contains(&format!(" {n} "))).then_some(3)
}

/// The channel of yt-dlp's channel search that fits the words best (among
/// equals the one with the most subscribers), as `{id, name, picture,
/// followers}`; none when no name fits.
pub fn fitting_channel(search: &str, all: &Value) -> Option<Value> {
    all.get("entries")?
        .as_array()?
        .iter()
        .filter_map(|e| {
            let id = e.get("channel_id")?.as_str().filter(|i| valid_channel_id(i))?;
            let name = e.get("channel").or_else(|| e.get("title"))?.as_str()?;
            let fit = channel_fit(search, name)?;
            let followers = e.get("channel_follower_count").and_then(Value::as_u64).unwrap_or(0);
            Some((fit, followers, json!({ "id": id, "name": name, "picture": pick_avatar(e).unwrap_or_default(), "followers": followers })))
        })
        .min_by_key(|(fit, followers, _)| (*fit, std::cmp::Reverse(*followers)))
        .map(|(_, _, c)| c)
}

/// YouTube's results page for channels only (`sp`).
const CHANNELS_ONLY: &str = "EgIQAg%3D%3D";

/// The channel a search means, if YouTube finds one whose name fits. Asked
/// in English: yt-dlp reads subscriber counts only in English.
pub fn youtube_search_channel(text: &str) -> Result<Option<Value>, String> {
    Ok(fitting_channel(text, &youtube_results(text, CHANNELS_ONLY, 1, 10, "")?))
}

/// The Trending tab's parts: Gaming, and Football by competition.
pub const TREND_SECTIONS: [&str; 10] = ["gaming", "europe", "national", "tr", "de", "en", "fr", "it", "es", "bjk"];

/// The search words each Trending part asks YouTube by default (several
/// searches are merged).
pub fn trend_words(section: &str) -> Vec<String> {
    let w: &[&str] = match section {
        "gaming" => &["gaming"],
        "europe" => &["Champions League highlights", "Europa League highlights", "Conference League highlights"],
        "national" => &["Türkiye milli takım maç özeti", "Germany national team highlights", "Nations League highlights", "European qualifiers highlights"],
        "tr" => &["Süper Lig maç özeti"],
        "de" => &["Bundesliga highlights"],
        "en" => &["Premier League highlights"],
        "fr" => &["Ligue 1 highlights"],
        "it" => &["Serie A highlights"],
        "es" => &["LaLiga highlights"],
        "bjk" => &["Beşiktaş maç özeti", "Besiktas highlights"],
        _ => &[],
    };
    w.iter().map(|s| s.to_string()).collect()
}

/// The searches a Trending part makes for the chosen video languages:
/// each search word once per language, asked in that language; Gaming,
/// Europe and the national teams also with the language's own word ("gaming
/// deutsch"), as their words alone find the whole world's videos. The
/// leagues' names are their country's already. No language: as they are.
pub fn trend_searches(section: &str, words: &[String], langs: &[String]) -> Vec<(String, String)> {
    let words: Vec<String> = words.iter().map(|w| w.trim().to_string()).filter(|w| !w.is_empty()).collect();
    let langs: Vec<&str> = langs.iter().map(String::as_str).filter(|l| valid_language(l)).collect();
    if langs.is_empty() {
        return words.into_iter().map(|w| (w, String::new())).collect();
    }
    let widen = matches!(section, "gaming" | "europe" | "national");
    let mut out = Vec::new();
    for w in &words {
        for l in &langs {
            let suffix = VIDEO_LANGUAGES.iter().find(|(c, _)| c == l).map_or("", |(_, s)| *s);
            let text = if widen && !suffix.is_empty() { format!("{w} {suffix}") } else { w.clone() };
            if !out.iter().any(|(t, _): &(String, String)| *t == text) {
                out.push((text, l.to_string()));
            }
        }
    }
    out
}

/// The pause between a Trending part's searches: 3 to 5 s (plan
/// 2026-12-06: one after the other, no burst).
pub fn trend_gap() -> Duration {
    let nanos = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.subsec_nanos()).unwrap_or(0);
    Duration::from_millis(3000 + u64::from(nanos % 2001))
}

/// A Trending part's page (0 the first; each search's next results): Gaming
/// is this week's most watched gaming videos; Football this week's videos
/// for each search, merged in turns (the most relevant of each first), each
/// video once. The
/// searches run one after the other, `trend_gap` apart; `progress` hears
/// the merged list after each but the last.
pub fn youtube_trending_page(section: &str, words: &[String], langs: &[String], page: usize, progress: impl Fn(&[Value])) -> Result<Vec<Value>, String> {
    let sp = if section == "gaming" { search_param("views", "week", "any") } else { search_param("relevance", "week", "any") };
    let searches: Vec<(String, String)> = trend_searches(section, words, langs).into_iter().take(8).collect();
    if searches.is_empty() {
        return Err("No search words for this part (Settings → Streams).".into());
    }
    let per = if searches.len() == 1 { 40 } else { 20 };
    let n = searches.len();
    let mut lists = Vec::new();
    let mut failed = None;
    for (i, (w, lang)) in searches.into_iter().enumerate() {
        if i > 0 {
            if crate::ending::closing() {
                break;
            }
            std::thread::sleep(trend_gap());
        }
        match youtube_search_range(&w, &sp, page * per + 1, (page + 1) * per, &lang) {
            Ok(l) => lists.push(l),
            Err(e) => failed = Some(e),
        }
        if i + 1 < n && !lists.is_empty() {
            progress(&merge_turns(lists.clone()));
        }
    }
    let merged = merge_turns(lists);
    if merged.is_empty() {
        if let Some(e) = failed {
            return Err(e);
        }
    }
    Ok(merged)
}

/// Lists merged in turns, each video once.
pub fn merge_turns(lists: Vec<Vec<Value>>) -> Vec<Value> {
    let mut out: Vec<Value> = Vec::new();
    let longest = lists.iter().map(Vec::len).max().unwrap_or(0);
    for i in 0..longest {
        for l in &lists {
            if let Some(v) = l.get(i) {
                if !out.iter().any(|o| o["id"] == v["id"]) {
                    out.push(v.clone());
                }
            }
        }
    }
    out
}

/// The text between `<tag ...>` and `</tag>` from `from` on.
fn xml_text<'a>(s: &'a str, tag: &str) -> Option<&'a str> {
    let start = s.find(&format!("<{tag}"))?;
    let open_end = start + s[start..].find('>')? + 1;
    let close = open_end + s[open_end..].find(&format!("</{tag}>"))?;
    Some(&s[open_end..close])
}

fn xml_unescape(s: &str) -> String {
    s.replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&#39;", "'").replace("&apos;", "'").replace("&amp;", "&")
}

/// A channel's public feed (Atom) as videos, newest first.
pub fn parse_feed(xml: &str) -> Vec<Value> {
    let channel = xml_text(xml, "author").and_then(|a| xml_text(a, "name")).map(xml_unescape).unwrap_or_default();
    let channel_id = full_channel_id(xml_text(xml, "yt:channelId").unwrap_or(""));
    xml.split("<entry>")
        .skip(1)
        .filter_map(|entry| {
            let id = xml_text(entry, "yt:videoId")?;
            if !valid_video_id(id) {
                return None;
            }
            let short = entry.contains("/shorts/");
            // An entry's own id where it has one (it keeps its "UC").
            let channel_id = xml_text(entry, "yt:channelId").map(full_channel_id).filter(|c| valid_channel_id(c)).unwrap_or_else(|| channel_id.clone());
            // Its views (media:statistics), as the feed had them when asked.
            let views = entry
                .split("<media:statistics")
                .nth(1)
                .and_then(|r| r.split("views=\"").nth(1))
                .and_then(|r| r.split('"').next())
                .and_then(|n| n.parse::<u64>().ok())
                .unwrap_or(0);
            Some(json!({
                "id": id,
                "short": short,
                "title": xml_unescape(xml_text(entry, "title").unwrap_or("")),
                "channel": channel,
                "channelId": channel_id,
                "duration": 0.0,
                "views": views,
                "live": false,
                "published": xml_text(entry, "published").unwrap_or(""),
                "picture": format!("https://i.ytimg.com/vi/{id}/mqdefault.jpg"),
            }))
        })
        .collect()
}

/// Where FreeTube keeps its profiles: its own folder, or the Flatpak's.
fn freetube_files() -> Vec<PathBuf> {
    let home = std::env::var_os("HOME").map(PathBuf::from).unwrap_or_default();
    let config = std::env::var_os("XDG_CONFIG_HOME").map(PathBuf::from).unwrap_or_else(|| home.join(".config"));
    vec![
        config.join("FreeTube").join("profiles.db"),
        home.join(".var/app/io.freetubeapp.FreeTube/config/FreeTube/profiles.db"),
    ]
}

/// FreeTube's subscriptions out of its profiles file (NeDB: a JSON document
/// a line, a later line of the same `_id` replacing an earlier one). Each
/// profile other than "All Channels" becomes a group.
pub fn freetube_subscriptions(text: &str) -> Vec<Channel> {
    let mut out: Vec<Channel> = Vec::new();
    for profile in crate::library::nedb(text) {
        let group = match profile.get("_id").and_then(Value::as_str) {
            Some("allChannels") => None,
            _ => profile.get("name").and_then(Value::as_str).map(|n| n.trim().chars().filter(|c| !c.is_control()).take(40).collect::<String>()).filter(|n| !n.is_empty()),
        };
        for sub in profile.get("subscriptions").and_then(Value::as_array).into_iter().flatten() {
            let Some(id) = sub.get("id").and_then(Value::as_str) else { continue };
            if !valid_channel_id(id) {
                continue;
            }
            let i = match out.iter().position(|c| c.id == id) {
                Some(i) => i,
                None => {
                    out.push(Channel { id: id.into(), name: sub.get("name").and_then(Value::as_str).unwrap_or(id).into(), groups: Vec::new() });
                    out.len() - 1
                }
            };
            if let Some(g) = &group {
                if !out[i].groups.contains(g) {
                    out[i].groups.push(g.clone());
                }
            }
        }
    }
    out
}

/// FreeTube's subscriptions on this computer; None without FreeTube.
pub fn freetube() -> Option<Vec<Channel>> {
    freetube_files().iter().find_map(|f| std::fs::read_to_string(f).ok()).map(|t| freetube_subscriptions(&t))
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct Channel {
    pub id: String,
    pub name: String,
    /// The groups it is in (as FreeTube's profiles), by name.
    pub groups: Vec<String>,
}

/// yt-dlp as the app runs it: without the user's own settings, and over
/// IPv4 only (plan 2026-12-06: YouTube trusts IPv6 addresses less and asks
/// for its bot check more often there).
pub fn ytdlp() -> Command {
    let mut c = Command::new("yt-dlp");
    c.args(["--ignore-config", "--force-ipv4"]);
    c
}

/// Whether /proc/net/if_inet6 lists a public IPv6 address (2000::/3, global
/// scope), not the documentation range. Nothing goes online.
pub fn public_ipv6_in(text: &str) -> bool {
    text.lines().any(|line| {
        let f: Vec<&str> = line.split_whitespace().collect();
        f.len() >= 6
            && f[0].len() == 32
            && f[0].bytes().all(|b| b.is_ascii_hexdigit())
            && matches!(f[0].as_bytes()[0], b'2' | b'3')
            && !f[0].to_ascii_lowercase().starts_with("20010db8")
            && f[3] == "00"
            && f[5] != "lo"
    })
}

/// A note for Settings and the log when this computer has a public IPv6
/// address ("" when not).
pub fn ipv6_note() -> String {
    let text = std::fs::read_to_string("/proc/net/if_inet6").unwrap_or_default();
    if public_ipv6_in(&text) {
        "This computer has a public IPv6 address. YouTube asks for its bot check more often over IPv6, so Game Companion asks YouTube over IPv4 only (yt-dlp, the player and the feeds).".into()
    } else {
        String::new()
    }
}

/// Twitch: one request at a time, a quarter second apart (as the meter asks).
fn wait_turn() {
    static NEXT: OnceLock<Mutex<Instant>> = OnceLock::new();
    wait_for(&NEXT, Duration::from_millis(250));
}

/// YouTube's feeds: several at once, their starts a little apart.
fn wait_feed_turn() {
    static NEXT: OnceLock<Mutex<Instant>> = OnceLock::new();
    wait_for(&NEXT, Duration::from_millis(60));
}

fn wait_for(next: &'static OnceLock<Mutex<Instant>>, gap: Duration) {
    let mut next = next.get_or_init(|| Mutex::new(Instant::now())).lock().unwrap_or_else(|p| p.into_inner());
    let now = Instant::now();
    if *next > now {
        std::thread::sleep(*next - now);
    }
    *next = Instant::now() + gap;
}

fn run_with_timeout(command: &mut Command, limit: Duration) -> Result<std::process::Output, String> {
    let ytdlp = command.get_program() == "yt-dlp";
    let child = crate::ending::spawn(command.stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::piped())).map_err(|e| e.to_string())?;
    let out = finish(child, limit)?;
    if ytdlp && !out.status.success() && is_bot_check(&String::from_utf8_lossy(&out.stderr)) {
        bot_check_seen();
    }
    Ok(out)
}

/// When YouTube last said "Sign in to confirm you're not a bot" (seconds
/// since 1970), from yt-dlp here or from the player's yt-dlp.
static BOT_CHECK_AT: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);
/// How long the background looks (lengths, dates, pictures) rest after
/// YouTube's bot check: more requests would only keep the block (MN,
/// 2026-11-22: no video played any more). A check again soon after a pause
/// doubles it, up to `BOT_PAUSE_LONGEST`.
pub const BOT_PAUSE: u64 = 30 * 60;
pub const BOT_PAUSE_LONGEST: u64 = 6 * 3600;
static BOT_PAUSE_NOW: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(BOT_PAUSE);

/// The next pause after a bot check: doubled when the last check was within
/// twice the last pause, else the first one again.
pub fn next_bot_pause(since_last: u64, last_pause: u64) -> u64 {
    if since_last < 2 * last_pause { (last_pause * 2).min(BOT_PAUSE_LONGEST) } else { BOT_PAUSE }
}

pub fn is_bot_check(text: &str) -> bool {
    text.contains("not a bot")
}

fn now_secs() -> u64 {
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_secs()).unwrap_or(0)
}

pub fn bot_check_seen() {
    use std::sync::atomic::Ordering::Relaxed;
    let now = now_secs();
    let was = BOT_CHECK_AT.swap(now, Relaxed);
    let pause = BOT_PAUSE_NOW.load(Relaxed);
    let since = now.saturating_sub(was);
    // Seen again while still resting: the same pause goes on.
    if since < pause {
        return;
    }
    let next = if was == 0 { BOT_PAUSE } else { next_bot_pause(since, pause) };
    BOT_PAUSE_NOW.store(next, Relaxed);
    crate::log::write("streams", &format!("youtube bot check: background looks paused for {} min", next / 60));
}

/// yt-dlp's version as days since 1970 ("2026.10.26", also "2026.10.26.1").
pub fn ytdlp_version_day(version: &str) -> Option<i64> {
    let mut parts = version.trim().split('.');
    let y: i64 = parts.next()?.parse().ok()?;
    let m: i64 = parts.next()?.parse().ok()?;
    let d: i64 = parts.next()?.parse().ok()?;
    if !(2020..3000).contains(&y) || !(1..=12).contains(&m) || !(1..=31).contains(&d) {
        return None;
    }
    // Days from civil (Howard Hinnant's algorithm).
    let (y, m) = if m <= 2 { (y - 1, m + 9) } else { (y, m - 3) };
    let era = y.div_euclid(400);
    let yoe = y - era * 400;
    let doy = (153 * m + 2) / 5 + d - 1;
    Some(era * 146_097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719_468)
}

/// Whether a PO token provider plugin for yt-dlp is installed (bgutil's or
/// another "getpot" one), in the places yt-dlp looks for plugins.
fn pot_provider_installed() -> bool {
    let mut places: Vec<PathBuf> = Vec::new();
    if let Ok(read) = std::fs::read_dir("/usr/lib") {
        for e in read.flatten() {
            if e.file_name().to_string_lossy().starts_with("python3") {
                places.push(e.path().join("site-packages"));
            }
        }
    }
    if let Some(home) = std::env::var_os("HOME").map(PathBuf::from) {
        places.push(home.join(".config/yt-dlp/plugins"));
        places.push(home.join(".yt-dlp/plugins"));
        places.push(home.join(".local/share/yt-dlp/plugins"));
    }
    places.iter().filter_map(|p| std::fs::read_dir(p).ok()).flatten().flatten().any(|e| {
        let n = e.file_name().to_string_lossy().to_lowercase();
        n.contains("bgutil") || n.contains("getpot")
    })
}

/// A line for Settings: yt-dlp's version and age, and whether a PO token
/// provider is there. Nothing goes online.
pub fn ytdlp_note() -> String {
    let out = run_with_timeout(Command::new("yt-dlp").arg("--version"), Duration::from_secs(15));
    let version = match out {
        Ok(o) if o.status.success() => String::from_utf8_lossy(&o.stdout).trim().to_string(),
        _ => return "yt-dlp is not installed: sudo pacman -S yt-dlp".into(),
    };
    let today = (now_secs() / 86_400) as i64;
    let mut note = match ytdlp_version_day(&version) {
        Some(day) => {
            let age = (today - day).max(0);
            if age > 45 {
                format!("yt-dlp {version} is {age} days old. YouTube changes often; an old yt-dlp fails more: sudo pacman -Syu yt-dlp.")
            } else {
                format!("yt-dlp {version} ({age} days old): up to date enough.")
            }
        }
        None => format!("yt-dlp {version}."),
    };
    note += if pot_provider_installed() {
        " A PO token provider is installed: yt-dlp uses it by itself."
    } else {
        " No PO token provider: if YouTube's bot check comes often, the AUR package python-bgutil-ytdlp-pot-provider can help (it makes tokens on this computer, without an account)."
    };
    note
}

/// Whether the background looks at YouTube rest now (its bot check).
pub fn youtube_paused() -> bool {
    use std::sync::atomic::Ordering::Relaxed;
    now_secs().saturating_sub(BOT_CHECK_AT.load(Relaxed)) < BOT_PAUSE_NOW.load(Relaxed)
}

pub(crate) fn finish(child: Child, limit: Duration) -> Result<std::process::Output, String> {
    let pid = child.id();
    let done = std::sync::Arc::new(std::sync::atomic::AtomicBool::new(false));
    let flag = done.clone();
    std::thread::spawn(move || {
        let end = Instant::now() + limit;
        while Instant::now() < end {
            if flag.load(std::sync::atomic::Ordering::Relaxed) {
                return;
            }
            std::thread::sleep(Duration::from_millis(200));
        }
        if !flag.load(std::sync::atomic::Ordering::Relaxed) {
            unsafe { libc::kill(pid as i32, libc::SIGKILL) };
        }
    });
    let out = child.wait_with_output().map_err(|e| e.to_string());
    done.store(true, std::sync::atomic::Ordering::Relaxed);
    out
}

/// A string for curl's config file (between double quotes).
pub(crate) fn curl_quote(s: &str) -> String {
    let mut out = String::from("\"");
    for c in s.chars() {
        match c {
            '\\' => out.push_str("\\\\"),
            '"' => out.push_str("\\\""),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

/// curl, its settings (headers, body, address) on stdin: a token never
/// shows in the process list.
fn curl(config: &str, limit: Duration) -> Result<Vec<u8>, String> {
    curl_with(&[], config, limit)
}

/// curl with some first arguments (`-q`: no `~/.curlrc`), its settings on stdin.
pub(crate) fn curl_with(first: &[&str], config: &str, limit: Duration) -> Result<Vec<u8>, String> {
    let mut child = crate::ending::spawn(Command::new("curl").args(first).args(["--config", "-"]).stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::piped()))
        .map_err(|e| format!("curl did not start: {e}"))?;
    if let Some(mut stdin) = child.stdin.take() {
        stdin.write_all(config.as_bytes()).map_err(|e| e.to_string())?;
    }
    let out = finish(child, limit)?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        let line = err.lines().rev().find(|l| !l.trim().is_empty()).unwrap_or("no answer").trim().to_string();
        return Err(line.trim_start_matches("curl: ").chars().take(200).collect());
    }
    Ok(out.stdout)
}

fn curl_base() -> String {
    "fail\nsilent\nshow-error\nlocation\nproto = \"=https\"\nproto-redir = \"=https\"\nmax-redirs = 3\nmax-time = 20\nmax-filesize = 4194304\n"
        .to_string()
}

/// Twitch's answer (its `data`).
pub fn twitch(body: &Value, token: Option<&str>) -> Result<Value, String> {
    wait_turn();
    let mut config = curl_base();
    config.push_str(&format!("header = {}\n", curl_quote(&format!("Client-Id: {TWITCH_CLIENT_ID}"))));
    config.push_str("header = \"Content-Type: application/json\"\n");
    if let Some(t) = token {
        config.push_str(&format!("header = {}\n", curl_quote(&format!("Authorization: OAuth {t}"))));
    }
    config.push_str(&format!("data-binary = {}\n", curl_quote(&body.to_string())));
    config.push_str(&format!("url = {}\n", curl_quote(TWITCH_GQL)));
    let bytes = curl(&config, Duration::from_secs(25)).map_err(|e| format!("Twitch: {e}"))?;
    let answer: Value = serde_json::from_slice(&bytes).map_err(|e| e.to_string())?;
    let mut data = answer.get("data").cloned().unwrap_or(Value::Null);
    if let Some(err) = answer.pointer("/errors/0/message").and_then(Value::as_str) {
        if data.is_null() {
            return Err(format!("Twitch: {err}"));
        }
        // Part answered: what was refused goes along, to say why when nothing came.
        let errors: Vec<Value> = answer["errors"].as_array().into_iter().flatten()
            .filter_map(|e| e.get("message").and_then(Value::as_str))
            .map(|m| json!(format!("Twitch: {m}")))
            .collect();
        if let Some(obj) = data.as_object_mut() {
            obj.insert("_errors".into(), Value::Array(errors));
        }
    }
    Ok(data)
}

/// A plain https GET (SponsorBlock), through curl.
pub fn get(url: &str, limit: Duration) -> Result<Vec<u8>, String> {
    if !url.starts_with("https://") {
        return Err("only https".into());
    }
    let mut config = curl_base();
    config.push_str(&format!("url = {}\n", curl_quote(url)));
    curl(&config, limit)
}

/// An https GET that follows no redirect (chat emotes: an answer that
/// points elsewhere is refused, so nothing is asked of another host).
pub fn get_direct(url: &str, limit: Duration) -> Result<Vec<u8>, String> {
    if !url.starts_with("https://") {
        return Err("only https".into());
    }
    let mut config = curl_base().replace("location\n", "");
    config.push_str(&format!("url = {}\n", curl_quote(url)));
    curl(&config, limit)
}

/// A YouTube channel's older videos (after its feed's 15): results `first`
/// to `last` of its videos tab, through yt-dlp.
pub fn youtube_channel_range(channel: &str, first: usize, last: usize) -> Result<Vec<Value>, String> {
    youtube_channel_tab(channel, "videos", first, last)
}

/// A channel's tab ("videos", or "streams" for its live streams, past and
/// to come), results `first` to `last`, through yt-dlp.
pub fn youtube_channel_tab(channel: &str, tab: &str, first: usize, last: usize) -> Result<Vec<Value>, String> {
    if !valid_channel_id(channel) {
        return Err("not a YouTube channel".into());
    }
    if !matches!(tab, "videos" | "streams") {
        return Err("not a channel tab".into());
    }
    let out = run_with_timeout(
        ytdlp()
            .args(["--no-warnings", "--flat-playlist", "--playlist-items", &format!("{}-{}", first.max(1), last.clamp(1, 600)), "--dump-single-json"])
            .args(["--extractor-args", "youtubetab:approximate_date", "--"])
            .arg(format!("https://www.youtube.com/channel/{channel}/{tab}")),
        Duration::from_secs(40),
    )?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        return Err(err.lines().rev().find(|l| !l.trim().is_empty()).unwrap_or("yt-dlp failed").chars().take(300).collect());
    }
    let all: Value = serde_json::from_slice(&out.stdout).map_err(|e| e.to_string())?;
    // The channel's own name and id where an entry lacks them.
    let name = all.get("channel").or_else(|| all.get("uploader")).and_then(Value::as_str).unwrap_or("");
    let mut list = search_entries(&all);
    for v in &mut list {
        if v["channel"].as_str().is_some_and(str::is_empty) {
            v["channel"] = json!(name);
        }
        if v["channelId"].as_str().is_some_and(str::is_empty) {
            v["channelId"] = json!(channel);
        }
    }
    crate::yt_lengths::learn(&list);
    Ok(list)
}

/// A video's description (its "info text"), asked only when the person
/// opens it (MN, 2026-12-15): yt-dlp's look at the video itself.
pub fn youtube_description(id: &str) -> Result<String, String> {
    if !valid_video_id(id) {
        return Err("not a YouTube video".into());
    }
    let out = run_with_timeout(
        Command::new("yt-dlp")
            .args(["--ignore-config", "--no-warnings", "--skip-download", "--no-playlist", "--ignore-no-formats-error"])
            .args(["--extractor-args", "youtube:player_client=visionos"])
            .args(["--print", "description", "--"])
            .arg(format!("https://www.youtube.com/watch?v={id}")),
        Duration::from_secs(40),
    )?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        return Err(err.lines().rev().find(|l| !l.trim().is_empty()).unwrap_or("yt-dlp failed").chars().take(300).collect());
    }
    let text = String::from_utf8_lossy(&out.stdout).trim().to_string();
    Ok(if text == "NA" { String::new() } else { text })
}

/// A link from a description that may be opened in the person's browser:
/// http(s) only, plain printable ASCII, no quotes or brackets, not too long.
pub fn link_ok(url: &str) -> bool {
    let rest = match url.strip_prefix("https://").or_else(|| url.strip_prefix("http://")) {
        Some(r) => r,
        None => return false,
    };
    let host = rest.split(['/', '?', '#']).next().unwrap_or("");
    url.len() <= 2048
        && url.bytes().all(|b| b.is_ascii_graphic() && !matches!(b, b'"' | b'\'' | b'<' | b'>' | b'`' | b'\\'))
        && host.contains('.')
        && !host.starts_with(['.', '-'])
        && host.bytes().all(|b| b.is_ascii_alphanumeric() || matches!(b, b'.' | b'-' | b':'))
}

/// Opens a description's link in the desktop's browser (xdg-open, not
/// waited for), only on the person's click (MN, 2026-12-15).
pub fn open_link(url: &str) -> Result<(), String> {
    if !link_ok(url) {
        return Err("not a web link".into());
    }
    let mut child = Command::new("xdg-open")
        .arg(url)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .map_err(|e| format!("xdg-open: {e}"))?;
    std::thread::spawn(move || {
        let _ = child.wait();
    });
    Ok(())
}

fn html_escape(text: &str) -> String {
    text.replace('&', "&amp;").replace('<', "&lt;").replace('>', "&gt;").replace('"', "&quot;")
}

/// "1:02:03" or "4:05" as seconds.
fn stamp_seconds(word: &str) -> Option<u64> {
    let parts: Vec<&str> = word.split(':').collect();
    if !(2..=3).contains(&parts.len()) || parts.iter().any(|p| p.is_empty() || p.len() > 2 || !p.bytes().all(|b| b.is_ascii_digit())) {
        return None;
    }
    if parts[1..].iter().any(|p| p.len() != 2) {
        return None;
    }
    Some(parts.iter().fold(0, |sum, p| sum * 60 + p.parse::<u64>().unwrap_or(0)))
}

/// A description as the styled text the panel shows: links as
/// `<a href>` (only those `link_ok` lets through), time marks as
/// `<a href="time:<seconds>">`, everything else escaped.
pub fn description_html(text: &str) -> String {
    let mut html = String::new();
    for (n, line) in text.lines().enumerate() {
        if n > 0 {
            html.push_str("<br>");
        }
        let mut first = true;
        for word in line.split(' ') {
            if !first {
                html.push(' ');
            }
            first = false;
            // Brackets and dots around a link or a time are not part of it.
            let core = word.trim_start_matches(['(', '[', '<']);
            let lead = &word[..word.len() - core.len()];
            let core_end = core.trim_end_matches([')', ']', '>', '.', ',', ';', '!']);
            let tail = &core[core_end.len()..];
            let bare = core_end.strip_prefix("www.").map(|_| format!("https://{core_end}"));
            let url = bare.as_deref().unwrap_or(core_end);
            if link_ok(url) {
                html.push_str(&format!("{}<a href=\"{}\">{}</a>{}", html_escape(lead), html_escape(url), html_escape(core_end), html_escape(tail)));
            } else if let Some(secs) = stamp_seconds(core_end.trim_end_matches(':')) {
                html.push_str(&format!("{}<a href=\"time:{secs}\">{}</a>{}", html_escape(lead), html_escape(core_end), html_escape(tail)));
            } else {
                html.push_str(&html_escape(word));
            }
        }
    }
    html
}

/// A channel's newest videos: its feed, or yt-dlp's look at its videos tab
/// when the feed fails (some channels' feeds answer 404; MN, Level1Techs).
/// yt-dlp's list has rough dates only.
pub fn youtube_channel_newest(channel: &str, n: usize) -> Result<Vec<Value>, String> {
    youtube_feed(channel).or_else(|e| youtube_channel_range(channel, 1, n).map_err(|_| e))
}

/// A channel picture's address as the app shows it: YouTube's picture
/// server only (yt3.ggpht.com; yt3.googleusercontent.com serves the same
/// pictures and is asked under the allowed name), sized 88 px square.
pub fn avatar_url(raw: &str) -> Option<String> {
    let raw = raw.trim();
    let rest = raw.strip_prefix("https:").or_else(|| raw.strip_prefix("http:")).unwrap_or(raw);
    let rest = rest.strip_prefix("//")?;
    let path = rest.strip_prefix("yt3.ggpht.com/").or_else(|| rest.strip_prefix("yt3.googleusercontent.com/"))?;
    // The size and look come after the last "=".
    let path = path.split_once('=').map_or(path, |(p, _)| p);
    let ok = !path.is_empty() && path.len() <= 400 && path.chars().all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | '/'));
    ok.then(|| format!("https://yt3.ggpht.com/{path}=s88-c-k-c0x00ffffff-no-rj"))
}

/// A channel's picture from yt-dlp's answer for its page: the uncropped
/// avatar, else a square one.
pub fn pick_avatar(info: &Value) -> Option<String> {
    let thumbs = info.get("thumbnails").and_then(Value::as_array)?;
    let url = |t: &Value| t.get("url").and_then(Value::as_str).and_then(avatar_url);
    thumbs
        .iter()
        .find(|t| t.get("id").and_then(Value::as_str) == Some("avatar_uncropped"))
        .and_then(url)
        .or_else(|| {
            thumbs
                .iter()
                .filter(|t| t.get("width").and_then(Value::as_u64).is_some_and(|w| w > 0 && Some(w) == t.get("height").and_then(Value::as_u64)))
                .find_map(url)
        })
}

/// A YouTube channel's picture, asked once through yt-dlp (its page, no
/// videos). Ok("") when the channel has none.
pub fn channel_picture(channel: &str) -> Result<String, String> {
    if !valid_channel_id(channel) {
        return Err("not a YouTube channel".into());
    }
    let out = run_with_timeout(
        ytdlp()
            .args(["--no-warnings", "--flat-playlist", "--playlist-items", "0", "--dump-single-json", "--"])
            .arg(format!("https://www.youtube.com/channel/{channel}")),
        Duration::from_secs(40),
    )?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        return Err(err.lines().rev().find(|l| !l.trim().is_empty()).unwrap_or("yt-dlp failed").chars().take(300).collect());
    }
    let all: Value = serde_json::from_slice(&out.stdout).map_err(|e| e.to_string())?;
    Ok(pick_avatar(&all).unwrap_or_default())
}

/// The channel pictures FreeTube keeps with its subscriptions (its
/// profiles file), by channel id.
pub fn freetube_pictures(text: &str) -> Vec<(String, String)> {
    let mut out: Vec<(String, String)> = Vec::new();
    for profile in crate::library::nedb(text) {
        for sub in profile.get("subscriptions").and_then(Value::as_array).into_iter().flatten() {
            let (Some(id), Some(pic)) = (sub.get("id").and_then(Value::as_str), sub.get("thumbnail").and_then(Value::as_str).and_then(avatar_url)) else {
                continue;
            };
            if valid_channel_id(id) && !out.iter().any(|(o, _)| o == id) {
                out.push((id.into(), pic));
            }
        }
    }
    out
}

/// FreeTube's channel pictures on this computer (read only).
pub fn freetube_pictures_here() -> Vec<(String, String)> {
    freetube_files().iter().find_map(|f| std::fs::read_to_string(f).ok()).map(|t| freetube_pictures(&t)).unwrap_or_default()
}

/// A YouTube channel's newest videos (its public feed).
pub fn youtube_feed(channel: &str) -> Result<Vec<Value>, String> {
    feed_of(channel, &format!("channel_id={channel}"))
}

/// The channel's regular videos only, without Shorts and streams: YouTube's
/// own list "UULF…" of the channel. Not documented by YouTube, so it may
/// stop working: then the plain feed has to do.
pub fn youtube_long_feed(channel: &str) -> Result<Vec<Value>, String> {
    feed_of(channel, &long_feed_query(channel))
}

fn long_feed_query(channel: &str) -> String {
    format!("playlist_id=UULF{}", channel.strip_prefix("UC").unwrap_or(channel))
}

/// Whether Shorts take up half or more of a feed's 15 places, so regular
/// videos fell out of it.
pub fn feed_crowded(feed: &[Value]) -> bool {
    feed.iter().filter(|v| v["short"] == true).count() * 2 >= 15
}

fn feed_of(channel: &str, query: &str) -> Result<Vec<Value>, String> {
    if !valid_channel_id(channel) {
        return Err("not a YouTube channel".into());
    }
    wait_feed_turn();
    let mut config = curl_base();
    // IPv4 only, as yt-dlp (`ytdlp`).
    config.push_str("ipv4\n");
    config.push_str(&format!("url = \"https://www.youtube.com/feeds/videos.xml?{query}\"\n"));
    let bytes = curl(&config, Duration::from_secs(25)).map_err(|e| format!("YouTube: {e}"))?;
    let mut list = parse_feed(&String::from_utf8_lossy(&bytes));
    // The channel asked for is the one that answered.
    for v in &mut list {
        if !v["channelId"].as_str().is_some_and(valid_channel_id) {
            v["channelId"] = json!(channel);
        }
    }
    Ok(list)
}

/// The twitch.tv `auth-token` as pasted (with or without "OAuth ").
pub fn twitch_token_of(text: &str) -> Option<String> {
    let t = text.trim();
    let t = t.strip_prefix("OAuth ").or_else(|| t.strip_prefix("oauth:")).unwrap_or(t).trim();
    (t.len() >= 20 && t.len() <= 64 && t.chars().all(|c| c.is_ascii_alphanumeric())).then(|| t.to_ascii_lowercase())
}

/// The token's own file, readable by the user alone, apart from the
/// settings (so a settings file shared for help holds no token).
fn token_file() -> Option<PathBuf> {
    crate::settings::Settings::path().map(|p| p.with_file_name("twitch.json"))
}

pub fn twitch_token() -> Option<String> {
    let text = std::fs::read_to_string(token_file()?).ok()?;
    let v: Value = serde_json::from_str(&text).ok()?;
    twitch_token_of(v.get("token")?.as_str()?)
}

pub fn save_twitch_token(token: Option<&str>) -> Result<(), String> {
    use std::os::unix::fs::OpenOptionsExt;
    let path = token_file().ok_or("no settings folder")?;
    match token {
        None => {
            let _ = std::fs::remove_file(&path);
            Ok(())
        }
        Some(t) => {
            if let Some(dir) = path.parent() {
                std::fs::create_dir_all(dir).map_err(|e| e.to_string())?;
            }
            let _ = std::fs::remove_file(&path);
            let mut f = std::fs::OpenOptions::new().write(true).create_new(true).mode(0o600).open(&path).map_err(|e| e.to_string())?;
            f.write_all(json!({ "token": t }).to_string().as_bytes()).map_err(|e| e.to_string())
        }
    }
}

/// The signed-in user's login, or why the token is refused.
pub fn twitch_whoami(token: &str) -> Result<String, String> {
    let data = twitch(&json!({ "query": "query { currentUser { login } }" }), Some(token))?;
    data.pointer("/currentUser/login").and_then(Value::as_str).map(str::to_string).ok_or_else(|| "Twitch did not take the token".into())
}

/// `streamlink` on the PATH.
pub fn streamlink_path() -> Option<PathBuf> {
    std::env::split_paths(&std::env::var_os("PATH")?).map(|d| d.join("streamlink")).find(|p| p.is_file())
}

pub fn streamlink_quality(q: &str) -> String {
    match q {
        "audio" => "audio_only,worst".into(),
        "best" => "best".into(),
        q => match q.parse::<u32>() {
            Ok(h) if (144..=2160).contains(&h) => format!("{h}p60,{h}p,best"),
            _ => "best".into(),
        },
    }
}

pub fn streamlink_args(url: &str, quality: &str, token: Option<&str>) -> Vec<String> {
    let mut a: Vec<String> = vec!["--stdout".into(), "--loglevel".into(), "error".into()];
    if let Some(t) = token {
        a.push("--twitch-api-header".into());
        a.push(format!("Authorization=OAuth {t}"));
    }
    a.push(url.into());
    a.push(streamlink_quality(quality));
    a
}

fn streamlinks() -> &'static Mutex<Vec<(String, Child)>> {
    static C: OnceLock<Mutex<Vec<(String, Child)>>> = OnceLock::new();
    C.get_or_init(|| Mutex::new(Vec::new()))
}

/// Starts Streamlink for player `slot` (stopping an earlier one): the
/// address mpv reads (`fdclose://` its pipe). `failed` gets Streamlink's
/// last error when it ends with one.
pub fn streamlink_start(slot: &str, url: &str, quality: &str, failed: impl FnOnce(String) + Send + 'static) -> Result<String, String> {
    use std::os::unix::process::CommandExt;
    streamlink_stop(slot);
    let exe = streamlink_path().ok_or("Streamlink isn't installed")?;
    let token = twitch_token();
    let mut command = Command::new(exe);
    command.args(streamlink_args(url, quality, token.as_deref())).stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::piped());
    // Ends with the app.
    unsafe {
        command.pre_exec(|| {
            libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM);
            Ok(())
        });
    }
    let mut child = command.spawn().map_err(|e| format!("Streamlink didn't start: {e}"))?;
    let out = child.stdout.take().ok_or("Streamlink gave no output")?;
    let err = child.stderr.take();
    let pid = child.id();
    streamlinks().lock().unwrap_or_else(|p| p.into_inner()).push((slot.to_string(), child));
    let slot = slot.to_string();
    let _ = std::thread::Builder::new().name("streamlink".into()).spawn(move || {
        let mut last = String::new();
        if let Some(err) = err {
            for line in BufReader::new(err).lines().map_while(Result::ok) {
                let line = line.trim().trim_start_matches("error:").trim().to_string();
                if !line.is_empty() {
                    last = line.chars().take(240).collect();
                }
            }
        }
        let mut list = streamlinks().lock().unwrap_or_else(|p| p.into_inner());
        if let Some(i) = list.iter().position(|(s, c)| *s == slot && c.id() == pid) {
            let (_, mut c) = list.remove(i);
            drop(list);
            let ok = c.wait().map(|s| s.success()).unwrap_or(false);
            if !ok && !last.is_empty() {
                failed(last);
            }
        }
    });
    Ok(format!("fdclose://{}", out.into_raw_fd()))
}

pub fn streamlink_stop(slot: &str) {
    let mut list = streamlinks().lock().unwrap_or_else(|p| p.into_inner());
    while let Some(i) = list.iter().position(|(s, _)| s == slot) {
        let (_, mut c) = list.remove(i);
        let _ = c.kill();
        let _ = c.wait();
    }
}

/// Whether a text holds letters of an Indian script: Devanagari (Hindi,
/// Marathi), Bengali, Gurmukhi (Punjabi), Gujarati, Odia, Tamil, Telugu,
/// Kannada, Malayalam (U+0900 to U+0D7F) or Devanagari Extended.
pub fn indian_script(text: &str) -> bool {
    text.chars().any(|c| matches!(c, '\u{0900}'..='\u{0D7F}' | '\u{A8E0}'..='\u{A8FF}'))
}

#[cfg(test)]
mod tests {
    use super::share_link;

    #[test]
    fn share_links() {
        assert_eq!(share_link("youtube", "dQw4w9WgXcQ", 0.0), "https://www.youtube.com/watch?v=dQw4w9WgXcQ");
        assert_eq!(share_link("youtube", "dQw4w9WgXcQ", 332.7), "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=332s");
        assert_eq!(share_link("twitch", "SomeOne", 90.0), "https://www.twitch.tv/someone");
        assert_eq!(share_link("twitchvod", "123", 3725.0), "https://www.twitch.tv/videos/123?t=1h2m5s");
        assert_eq!(share_link("twitchclip", "Funny-Clip_1", 30.0), "https://clips.twitch.tv/Funny-Clip_1");
        for (kind, id) in [("youtube", "x&y=1"), ("twitch", "a/b"), ("jellyfin", "abc"), ("file", "/tmp/a.mkv")] {
            assert_eq!(share_link(kind, id, 10.0), "", "{kind} {id}");
        }
        assert_eq!(share_link("youtube", "dQw4w9WgXcQ", f64::NAN), "https://www.youtube.com/watch?v=dQw4w9WgXcQ");
    }

    #[test]
    fn public_ipv6_found_offline() {
        let line = |addr: &str, scope: &str, dev: &str| format!("{addr} 02 40 {scope} 00 {dev}\n");
        assert!(public_ipv6_in(&line("2a0204b8000000000000000000000001", "00", "enp5s0")));
        // Link local, unique local, loopback, documentation: not public.
        assert!(!public_ipv6_in(&line("fe800000000000000000000000000001", "20", "enp5s0")));
        assert!(!public_ipv6_in(&line("fd000000000000000000000000000001", "00", "enp5s0")));
        assert!(!public_ipv6_in(&line("00000000000000000000000000000001", "10", "lo")));
        assert!(!public_ipv6_in(&line("20010db8000000000000000000000001", "00", "enp5s0")));
        assert!(!public_ipv6_in(""));
    }

    #[test]
    fn ytdlp_versions() {
        assert_eq!(ytdlp_version_day("1970.01.01"), None);
        assert_eq!(ytdlp_version_day("2026.10.26").zip(ytdlp_version_day("2026.11.23")).map(|(a, b)| b - a), Some(28));
        assert!(ytdlp_version_day("2026.10.26.1\n").is_some());
        assert_eq!(ytdlp_version_day("nightly"), None);
    }

    #[test]
    fn bot_pauses_grow() {
        assert_eq!(next_bot_pause(40 * 60, BOT_PAUSE), 60 * 60);
        assert_eq!(next_bot_pause(5 * 3600, 4 * 3600), BOT_PAUSE_LONGEST);
        assert_eq!(next_bot_pause(3 * 3600, BOT_PAUSE), BOT_PAUSE);
    }

    #[test]
    fn description_links() {
        assert!(link_ok("https://pobb.in/aB3xK9"));
        assert!(link_ok("http://example.com/a?b=c&d=e#f"));
        assert!(!link_ok("file:///etc/passwd"));
        assert!(!link_ok("javascript:alert(1)"));
        assert!(!link_ok("https://-x.example/"));
        assert!(!link_ok("https://exa mple.com"));
        assert!(!link_ok("https://example.com/\"onclick"));
        assert!(!link_ok("--version"));
        let html = description_html("Build: https://pobb.in/aB3xK9.\n0:00 Intro <b>\n(www.example.com) 1:02:03");
        assert_eq!(
            html,
            "Build: <a href=\"https://pobb.in/aB3xK9\">https://pobb.in/aB3xK9</a>.<br><a href=\"time:0\">0:00</a> Intro &lt;b&gt;<br>(<a href=\"https://www.example.com\">www.example.com</a>) <a href=\"time:3723\">1:02:03</a>"
        );
        assert_eq!(description_html("at 12:5 or 1:2:3 x"), "at 12:5 or 1:2:3 x");
    }

    #[test]
    fn feed_views() {
        let xml = "<feed><author><name>A</name></author><entry><yt:videoId>dQw4w9WgXcQ</yt:videoId><title>T</title>\
            <published>2026-11-14T08:00:00+00:00</published><media:group><media:community><media:starRating count=\"5\"/>\
            <media:statistics views=\"12345\"/></media:community></media:group></entry></feed>";
        assert_eq!(parse_feed(xml)[0]["views"], 12345);
    }

    #[test]
    fn channel_ids_in_full() {
        assert_eq!(super::full_channel_id("Xa4hXRHFYlbg_3A5Vh1Jbw"), "UCXa4hXRHFYlbg_3A5Vh1Jbw");
        assert_eq!(super::full_channel_id("UCXa4hXRHFYlbg_3A5Vh1Jbw"), "UCXa4hXRHFYlbg_3A5Vh1Jbw");
        assert_eq!(super::full_channel_id("not one"), "not one");
        // The feed's top gives the id without "UC"; an entry's own id wins.
        let xml = "<feed><yt:channelId>Xa4hXRHFYlbg_3A5Vh1Jbw</yt:channelId><author><name>A</name></author>\
            <entry><yt:videoId>dQw4w9WgXcQ</yt:videoId><title>T</title><published>2026-11-14T08:00:00+00:00</published></entry></feed>";
        let v = super::parse_feed(xml);
        assert_eq!(v[0]["channelId"], "UCXa4hXRHFYlbg_3A5Vh1Jbw");
    }

    #[test]
    fn rough_dates_from_ytdlp() {
        let all = serde_json::json!({ "entries": [
            { "id": "dQw4w9WgXcQ", "title": "A", "timestamp": 1_700_000_000u64, "duration": 212.0 },
            { "id": "aaaaaaaaaaa", "title": "B" }
        ] });
        let list = super::search_entries(&all);
        assert_eq!(list[0]["published"], "2023-11-14T22:13:20Z");
        assert_eq!(list[0]["rough"], true);
        assert_eq!(list[1]["published"], "");
        assert_eq!(list[1]["rough"], false);
    }

    #[test]
    fn channel_of_a_search() {
        assert_eq!(super::plain_name("Ender BALKIR"), "ender balkir");
        assert_eq!(super::plain_name("Ender Balkır"), "ender balkir");
        assert_eq!(super::plain_name("ENDER BALKİR  |  Şarkı"), "ender balkir sarki");
        let id = |c: char| format!("UC{}", c.to_string().repeat(22));
        let all = serde_json::json!({ "entries": [
            { "channel_id": id('a'), "channel": "Ender Balkır Fan", "channel_follower_count": 900_000u64 },
            { "channel_id": id('b'), "channel": "Ender Balkır", "channel_follower_count": 12u64 },
            { "channel_id": id('c'), "channel": "Ender Balkır", "channel_follower_count": 250_000u64,
              "thumbnails": [{ "url": "//yt3.ggpht.com/abc=s88-c-k", "width": 88, "height": 88 }] },
            { "channel_id": id('d'), "channel": "Kalan Müzik", "channel_follower_count": 9_000_000u64 },
            { "channel_id": "bad", "channel": "Ender Balkır" }
        ] });
        let hit = super::fitting_channel("ender balkir", &all).unwrap();
        assert_eq!(hit["id"], id('c'));
        assert_eq!(hit["name"], "Ender Balkır");
        assert_eq!(hit["followers"], 250_000);
        assert!(hit["picture"].as_str().unwrap().starts_with("https://yt3.ggpht.com/abc="));
        assert_eq!(super::fitting_channel("enderbalkır", &all).unwrap()["id"], id('c'));
        // More words than the name; a part of a word or another name is none.
        assert_eq!(super::fitting_channel("kalan muzik ruhumda", &all).unwrap()["id"], id('d'));
        assert!(super::fitting_channel("bal", &all).is_none());
        assert!(super::fitting_channel("sinasi soysuren", &all).is_none());
        assert!(super::fitting_channel("", &all).is_none());
    }

    #[test]
    fn finds_indian_scripts() {
        assert!(super::indian_script("Minecraft लाइव स्ट्रीम"));
        assert!(super::indian_script("தமிழ் gaming"));
        assert!(super::indian_script("বাংলা"));
        assert!(!super::indian_script("Fußball Bundesliga Highlights"));
        assert!(!super::indian_script("Türkçe oyun · 日本語 · Русский"));
    }

    #[test]
    fn trend_searches_follow_languages() {
        let w = vec!["gaming".to_string()];
        assert_eq!(trend_searches("gaming", &w, &[]), vec![("gaming".to_string(), String::new())]);
        let l = vec!["de".to_string(), "tr".to_string(), "en".to_string(), "xx".to_string()];
        let s = trend_searches("gaming", &w, &l);
        assert_eq!(s, vec![("gaming deutsch".into(), "de".into()), ("gaming türkçe".into(), "tr".into()), ("gaming".into(), "en".into())]);
        // The leagues' names stay: once per language, asked in it.
        let b = trend_searches("de", &["Bundesliga highlights".to_string()], &l);
        assert_eq!(b, vec![("Bundesliga highlights".into(), "de".into())]);
    }

    #[test]
    fn base_follows_redirects_only_where_meant() {
        assert!(curl_base().contains("\nlocation\n"));
        assert!(!curl_base().replace("location\n", "").contains("location"));
    }

    use super::*;

    #[test]
    fn followed_ids_page_by_page() {
        let p1 = json!({ "user": { "follows": { "edges": [{ "cursor": "c1", "node": { "id": "11" } }, { "cursor": "c2", "node": { "id": "12" } }], "pageInfo": { "hasNextPage": true } } } });
        let p2 = json!({ "user": { "follows": { "edges": [{ "cursor": "c3", "node": { "id": "12" } }, { "node": { "id": "13" } }], "pageInfo": { "hasNextPage": false } } } });
        assert_eq!(followed_page_cursor(&p1).as_deref(), Some("c2"));
        assert_eq!(followed_page_cursor(&p2), None);
        assert_eq!(followed_ids(&[p1, p2]), ["11", "12", "13"]);
        let q = twitch_query("ids", &json!(["1", "x", "22"])).unwrap();
        assert_eq!(q["variables"]["i"], json!(["1", "22"]));
        assert_eq!(twitch_query("followedIds", &Value::Null).unwrap()["variables"]["cursor"], Value::Null);
        assert_eq!(ytdl_format("best"), "bestvideo+bestaudio/best");
        assert_eq!(streamlink_quality("best"), "best");
    }

    #[test]
    fn addresses_only_of_twitch_and_youtube() {
        assert_eq!(stream_url("twitch", "Some_One").unwrap(), "https://www.twitch.tv/some_one");
        assert_eq!(stream_url("youtube", "dQw4w9WgXcQ").unwrap(), "https://www.youtube.com/watch?v=dQw4w9WgXcQ");
        assert!(stream_url("twitch", "a/b").is_err());
        assert!(stream_url("youtube", "short").is_err());
        assert!(stream_url("file", "x").is_err());
    }

    #[test]
    fn pasted_links_give_the_video() {
        for t in [
            "dQw4w9WgXcQ",
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=10",
            "https://youtu.be/dQw4w9WgXcQ?si=x",
            "https://m.youtube.com/shorts/dQw4w9WgXcQ",
        ] {
            assert_eq!(video_id_of(t).as_deref(), Some("dQw4w9WgXcQ"), "{t}");
        }
        assert_eq!(video_id_of("aion 2 guide"), None);
        // Words of eleven letters are searched, not played.
        for word in ["stormveawer", "Stormweaver", "PlayStation", "witcher-iii", "path_of_exi"] {
            assert_eq!(video_id_of(word), None, "{word}");
        }
        // Links with such an id still play.
        assert_eq!(video_id_of("https://youtu.be/abcdefghijk").as_deref(), Some("abcdefghijk"));
        assert_eq!(video_id_of("https://example.com/watch?v=dQw4w9WgXcQ"), None);
        // Embedded and music links (from Brave, src/browser_link.rs).
        for link in [
            "https://www.youtube.com/embed/dQw4w9WgXcQ?autoplay=1",
            "https://www.youtube-nocookie.com/embed/dQw4w9WgXcQ",
            "https://music.youtube.com/watch?v=dQw4w9WgXcQ&list=x",
            "https://www.youtube.com/watch?feature=share&v=dQw4w9WgXcQ#t=4",
        ] {
            assert_eq!(video_id_of(link).as_deref(), Some("dQw4w9WgXcQ"), "{link}");
        }
        assert_eq!(video_id_of("https://evilyoutube.com/embed/dQw4w9WgXcQ"), None);
    }

    #[test]
    fn twitch_answers_become_cards() {
        let data = json!({ "game": { "streams": { "edges": [
            { "node": { "title": "T", "viewersCount": 5, "createdAt": "2026-11-12T10:00:00Z",
              "previewImageURL": "https://static-cdn.jtvnw.net/p.jpg", "game": { "displayName": "AION 2" },
              "broadcaster": { "login": "one", "displayName": "One", "profileImageURL": "" } } },
            { "node": { "title": "U", "viewersCount": 50, "broadcaster": { "login": "two", "displayName": "Two" } } }
        ] } } });
        let cards = twitch_cards(&data);
        assert_eq!(cards.len(), 2);
        assert_eq!(cards[0]["login"], "two");
        assert_eq!(cards[1]["game"], "AION 2");
        assert_eq!(cards[1]["live"], true);
        let data = json!({ "users": [ { "login": "off", "stream": null }, { "login": "on", "stream": { "viewersCount": 1 } } ] });
        let cards = twitch_cards(&data);
        assert_eq!(cards[0]["login"], "on");
        assert_eq!(cards[1]["live"], false);
    }

    #[test]
    fn twitch_queries_check_what_they_send() {
        assert!(twitch_query("search", &json!("")).is_err());
        assert!(twitch_query("user", &json!("no spaces")).is_err());
        let q = twitch_query("channels", &json!(["Good", "bad name", "x"])).unwrap();
        assert_eq!(q["variables"]["l"], json!(["good", "x"]));
        assert!(twitch_query("live", &json!("AION 2")).unwrap()["query"].as_str().unwrap().contains("game(name"));
        let q = twitch_query_after("live", &Value::Null, Some("abc=")).unwrap();
        assert!(q["query"].as_str().unwrap().contains("streams(first: 30, after: \"abc=\")"));
        assert!(!twitch_query("live", &Value::Null).unwrap()["query"].as_str().unwrap().contains("after"));
        assert!(!twitch_query_after("categories", &Value::Null, Some("bad cursor")).unwrap()["query"].as_str().unwrap().contains("after"));
        assert!(!twitch_query_after("categories", &Value::Null, Some("x\"}")).unwrap()["query"].as_str().unwrap().contains("after"));
        let sorted = twitch_query_page("liveSorted", &Value::Null, Some("abc="), None).unwrap();
        assert!(sorted["query"].as_str().unwrap().contains("streams(first: 30, after: \"abc=\", options: { sort: VIEWER_COUNT })"));
        let sorted_game = twitch_query_page("liveMoreSorted", &json!("AION 2"), None, Some(60)).unwrap();
        assert!(sorted_game["query"].as_str().unwrap().contains("streams(first: 60, options: { sort: VIEWER_COUNT })"));
        assert!(sorted_game["query"].as_str().unwrap().contains("broadcastSettings"), "the filters' fields");
        let long = twitch_query_page("live", &Value::Null, None, Some(60)).unwrap();
        assert!(long["query"].as_str().unwrap().contains("streams(first: 60)"));
        let capped = twitch_query_page("categories", &Value::Null, None, Some(500)).unwrap();
        assert!(capped["query"].as_str().unwrap().contains("games(first: 100)"));
        let game = twitch_query_page("live", &json!("AION 2"), None, Some(90)).unwrap();
        assert!(game["query"].as_str().unwrap().contains("streams(first: 90)"));
        let v = twitch_query_after("videos", &json!("someone"), Some("xyz")).unwrap();
        assert!(v["query"].as_str().unwrap().contains("after: \"xyz\", sort"));
        let page = json!({ "streams": { "edges": [{ "cursor": "c1" }, { "cursor": "c2" }], "pageInfo": { "hasNextPage": true } } });
        assert_eq!(next_cursor(&page, "/streams").as_deref(), Some("c2"));
        let end = json!({ "streams": { "edges": [{ "cursor": "c1" }], "pageInfo": { "hasNextPage": false } } });
        assert_eq!(next_cursor(&end, "/streams"), None);
        assert!(twitch_query("other", &Value::Null).is_err());
    }

    #[test]
    fn feeds_and_freetube_and_tokens() {
        let xml = r#"<feed><yt:channelId>UCabcdefghijklmnopqrstuv</yt:channelId><author><name>A &amp; B</name></author>
            <entry><yt:videoId>dQw4w9WgXcQ</yt:videoId><title>Hi &quot;there&quot;</title><published>2026-11-12T08:00:00+00:00</published></entry>
            <entry><yt:videoId>bad</yt:videoId><title>x</title></entry></feed>"#;
        let v = parse_feed(xml);
        assert_eq!(v.len(), 1);
        assert_eq!(v[0]["title"], "Hi \"there\"");
        assert_eq!(v[0]["channel"], "A & B");
        let db = r#"{"_id":"allChannels","subscriptions":[{"id":"UCabcdefghijklmnopqrstuv","name":"One"}]}
{"_id":"p2","subscriptions":[{"id":"UCabcdefghijklmnopqrstuv","name":"One"},{"id":"nope","name":"x"}]}"#;
        assert_eq!(freetube_subscriptions(db), vec![Channel { id: "UCabcdefghijklmnopqrstuv".into(), name: "One".into(), groups: Vec::new() }]);
        let db = r#"{"_id":"allChannels","name":"All Channels","subscriptions":[{"id":"UCabcdefghijklmnopqrstuv","name":"One"}]}
{"_id":"g1","name":"Gaming","subscriptions":[{"id":"UCabcdefghijklmnopqrstuv","name":"One"}]}"#;
        assert_eq!(freetube_subscriptions(db)[0].groups, vec!["Gaming".to_string()]);
        assert_eq!(twitch_token_of(" OAuth abcdefghij0123456789ABCDEFGHIJ "), Some("abcdefghij0123456789abcdefghij".into()));
        assert_eq!(twitch_token_of("short"), None);
        assert_eq!(query_encode("AION 2 türkçe&x"), "AION+2+t%C3%BCrk%C3%A7e%26x");
        assert_eq!(curl_quote("a\"b\\c"), "\"a\\\"b\\\\c\"");
    }

    #[test]
    fn search_filters_and_trending() {
        // YouTube's own: videos sorted by upload date; this week's, by views.
        assert_eq!(search_param("date", "any", "any"), "CAISAhAB");
        assert_eq!(search_param("views", "week", "any"), "CAMSBAgDEAE%3D");
        assert_eq!(search_param("relevance", "any", "long"), "EgQQARgC");
        assert_eq!(trend_words("tr"), vec!["Süper Lig maç özeti".to_string()]);
        assert!(trend_words("x").is_empty());
        assert_eq!(trend_words("bjk").len(), 2);
        let a = vec![json!({"id": "1"}), json!({"id": "2"})];
        let b = vec![json!({"id": "2"}), json!({"id": "3"}), json!({"id": "4"})];
        let ids: Vec<Value> = merge_turns(vec![a, b]).into_iter().map(|v| v["id"].clone()).collect();
        assert_eq!(ids, vec![json!("1"), json!("2"), json!("3"), json!("4")]);
        assert!(youtube_search_with("x", "bad&sp", 5, "").is_err());
    }

    #[test]
    fn twitch_categories_and_recordings() {
        let data = json!({ "games": { "edges": [
            { "node": { "name": "Lost Ark", "displayName": "Lost Ark", "viewersCount": 9, "boxArtURL": "https://static-cdn.jtvnw.net/a.jpg" } },
            { "node": { "name": "AION 2", "displayName": "AION 2", "viewersCount": 21 } } ] } });
        let c = twitch_categories(&data);
        assert_eq!(c[0]["name"], "AION 2");
        let data = json!({ "user": {
            "videos": { "edges": [{ "node": { "id": "123", "title": "Raid", "lengthSeconds": 3600 } }, { "node": { "id": "x/y" } }] },
            "clips": { "edges": [{ "node": { "slug": "Funny-Clip_1", "title": "Ha", "durationSeconds": 30 } }] } } });
        let r = twitch_recordings(&data);
        assert_eq!(r.len(), 2);
        assert_eq!(r[0]["kind"], "vod");
        assert_eq!(r[1]["id"], "Funny-Clip_1");
        assert_eq!(stream_url("twitchvod", "123").unwrap(), "https://www.twitch.tv/videos/123");
        assert_eq!(stream_url("twitchclip", "Funny-Clip_1").unwrap(), "https://clips.twitch.tv/Funny-Clip_1");
        assert!(stream_url("twitchvod", "12a").is_err());
        let card = twitch_card(&json!({ "login": "one", "broadcastSettings": { "language": "DE" } }), Some(&json!({ "type": "rerun" }))).unwrap();
        assert_eq!(card["rerun"], true);
        assert_eq!(card["language"], "de");
        assert!(twitch_query("liveMore", &json!("AION 2")).unwrap()["query"].as_str().unwrap().contains("broadcastSettings"));
        assert!(twitch_query("videos", &json!("bad name")).is_err());
    }

    #[test]
    fn streamlink_gets_the_channel_and_a_quality() {
        assert_eq!(streamlink_quality("720"), "720p60,720p,best");
        assert_eq!(streamlink_quality("audio"), "audio_only,worst");
        let a = streamlink_args("https://www.twitch.tv/x", "1080", Some("tok"));
        assert_eq!(&a[3..5], ["--twitch-api-header", "Authorization=OAuth tok"]);
        assert_eq!(ytdl_format("audio"), "bestaudio/best");
    }

    // Online (cargo test -- --ignored): Twitch and YouTube answer as expected.
    #[test]
    #[ignore]
    fn twitch_and_youtube_answer() {
        let cards = twitch_cards(&twitch(&twitch_query("live", &json!("Just Chatting")).unwrap(), None).unwrap());
        assert!(!cards.is_empty(), "no live streams");
        assert!(cards[0]["live"].as_bool().unwrap());
        let c = youtube_search_channel("ender balkir").unwrap().unwrap();
        assert_eq!(c["id"], "UCLeX1hnCupIWxPtLIoq-4xQ");
        let found = youtube_search_with("aion 2", "CAI%3D", 20, "").unwrap();
        assert!(!found.is_empty());
        let channel = found.iter().find_map(|v| v["channelId"].as_str().filter(|c| valid_channel_id(c))).unwrap().to_string();
        assert!(!youtube_feed(&channel).unwrap().is_empty());
    }
    #[test]
    fn channel_pictures() {
        let want = "https://yt3.ggpht.com/abc-DEF_1/x=s88-c-k-c0x00ffffff-no-rj";
        assert_eq!(avatar_url("https://yt3.googleusercontent.com/abc-DEF_1/x=s0").as_deref(), Some(want));
        assert_eq!(avatar_url("https://yt3.ggpht.com/abc-DEF_1/x=s176-c-k").as_deref(), Some(want));
        assert_eq!(avatar_url("//yt3.ggpht.com/abc-DEF_1/x").as_deref(), Some(want));
        // Other hosts and odd paths: nothing.
        assert_eq!(avatar_url("https://example.com/abc=s0"), None);
        assert_eq!(avatar_url("https://yt3.ggpht.com.example.com/abc"), None);
        assert_eq!(avatar_url("https://yt3.ggpht.com/a?b"), None);
        let info = json!({ "thumbnails": [
            { "url": "https://yt3.googleusercontent.com/banner=w1060", "id": "banner_uncropped" },
            { "url": "https://yt3.googleusercontent.com/sq=s900", "width": 900, "height": 900, "id": "7" },
            { "url": "https://yt3.googleusercontent.com/av=s0", "id": "avatar_uncropped" }
        ] });
        assert_eq!(pick_avatar(&info).as_deref(), Some("https://yt3.ggpht.com/av=s88-c-k-c0x00ffffff-no-rj"));
        let square = json!({ "thumbnails": [{ "url": "https://yt3.googleusercontent.com/wide=w1060", "width": 1060, "height": 175 },
            { "url": "https://yt3.googleusercontent.com/sq=s900", "width": 900, "height": 900 }] });
        assert_eq!(pick_avatar(&square).as_deref(), Some("https://yt3.ggpht.com/sq=s88-c-k-c0x00ffffff-no-rj"));
        assert_eq!(pick_avatar(&json!({})), None);
        let db = r#"{"_id":"allChannels","name":"All Channels","subscriptions":[{"id":"UCabcdefghijklmnopqrstuv","name":"One","thumbnail":"https://yt3.ggpht.com/one=s176-c-k"},{"id":"UCbbbbbbbbbbbbbbbbbbbbbb","name":"Two","thumbnail":"https://evil.example/x"}]}"#;
        assert_eq!(freetube_pictures(db), vec![("UCabcdefghijklmnopqrstuv".to_string(), "https://yt3.ggpht.com/one=s88-c-k-c0x00ffffff-no-rj".to_string())]);
    }

    #[test]
    #[ignore = "needs YouTube"]
    fn channel_picture_from_youtube() {
        let pic = channel_picture("UCBR8-60-B28hp2BmDPdntcQ").unwrap();
        assert!(pic.starts_with("https://yt3.ggpht.com/"), "{pic}");
    }
    #[test]
    fn twitch_browse_requests() {
        let q = twitch_browse_query(BROWSE_POPULAR[0], Some("eyJzIjozMH0="), None);
        assert_eq!(q["operationName"], "BrowsePage_Popular");
        assert_eq!(q["variables"]["cursor"], "eyJzIjozMH0=");
        assert_eq!(q["variables"]["limit"], 30);
        assert_eq!(q["variables"]["options"]["sort"], "VIEWER_COUNT");
        assert_eq!(q["extensions"]["persistedQuery"]["sha256Hash"], BROWSE_POPULAR[0]);
        // The first page has no cursor; a longer list asks more, at most 100.
        let q = twitch_browse_query(BROWSE_POPULAR[1], None, Some(500));
        assert!(q["variables"].get("cursor").is_none());
        assert_eq!(q["variables"]["limit"], 100);
        assert!(twitch_browse_query(BROWSE_POPULAR[0], Some("a\"b"), None)["variables"].get("cursor").is_none());
        // Its answer: streams with broadcasters, as the written-out query's.
        let data = json!({ "streams": { "edges": [
            { "cursor": "c1", "node": { "title": "One", "viewersCount": 900, "type": "live", "previewImageURL": "https://static-cdn.jtvnw.net/p.jpg",
              "game": { "displayName": "Path of Exile" }, "broadcaster": { "login": "one", "displayName": "One", "profileImageURL": "" } } },
            { "cursor": "c2", "node": { "title": "Two", "viewersCount": 800, "broadcaster": { "login": "two", "displayName": "Two" } } }
        ], "pageInfo": { "hasNextPage": true } } });
        assert!(browse_answered(&data));
        assert_eq!(next_cursor(&data, "/streams").as_deref(), Some("c2"));
        let cards = twitch_cards(&data);
        assert_eq!(cards.len(), 2);
        assert_eq!(cards[0]["login"], "one");
        assert_eq!(cards[0]["game"], "Path of Exile");
        // A refused id: not an answer.
        assert!(!browse_answered(&json!({ "_errors": ["Twitch: PersistedQueryNotFound"] })));
        assert!(!browse_answered(&json!({ "streams": null })));
    }
    #[test]
    fn feeds_crowded_by_shorts() {
        let feed = |shorts: usize| (0..15).map(|n| json!({ "short": n < shorts })).collect::<Vec<_>>();
        assert!(feed_crowded(&feed(8)));
        assert!(!feed_crowded(&feed(7)));
        assert!(!feed_crowded(&[]));
        assert_eq!(long_feed_query("UCabc"), "playlist_id=UULFabc");
    }

    #[test]
    fn twitch_sweeps() {
        let names: Vec<String> = ["Just Chatting", "", "Path of Exile 2"].iter().map(|s| s.to_string()).collect();
        let q = twitch_sweep_query(&names, false).unwrap();
        let text = q["query"].as_str().unwrap();
        assert!(text.starts_with("query($g0: String!, $g1: String!) {"), "{text}");
        assert!(text.contains("c1: game(name: $g1) { streams(first: 30)"));
        assert_eq!(q["variables"]["g1"], "Path of Exile 2");
        assert!(!text.contains("broadcastSettings"));
        assert!(twitch_sweep_query(&names, true).unwrap()["query"].as_str().unwrap().contains("broadcastSettings"));
        assert!(twitch_sweep_query(&[], false).is_err());
        let many: Vec<String> = (0..20).map(|i| format!("Game {i}")).collect();
        assert_eq!(twitch_sweep_query(&many, false).unwrap()["variables"].as_object().unwrap().len(), SWEEP);
        let node = |l: &str, v: u64| json!({ "node": { "title": "t", "viewersCount": v, "broadcaster": { "login": l, "displayName": l } } });
        let data = json!({
            "c0": { "streams": { "edges": [node("a", 500), node("b", 900)] } },
            "c1": { "streams": { "edges": [node("b", 900), node("c", 700)] } },
            "c2": null,
            "_errors": ["Twitch: something"]
        });
        let cards = sweep_cards(&data);
        let logins: Vec<&str> = cards.iter().map(|c| c["login"].as_str().unwrap()).collect();
        assert_eq!(logins, ["b", "c", "a"]);
    }
}
