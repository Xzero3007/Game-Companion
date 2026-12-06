// Shared by the extension's pages and its worker.
// The native messaging host Game Companion's Settings → Streams → YouTube
// installs ("Play YouTube links from Brave here"; src/browser_link.rs).
const GC_HOST = "io.github.xzero3007.game_companion";

// A YouTube video id: 11 letters, digits, - or _.
function gcValidId(id) {
  return typeof id === "string" && /^[A-Za-z0-9_-]{11}$/.test(id);
}

// Hands a video to Game Companion: resolves to "" when it took it, else to
// what went wrong.
function gcPlay(id) {
  return new Promise((resolve) => {
    if (!gcValidId(id)) return resolve("Not a YouTube video.");
    chrome.runtime.sendNativeMessage(GC_HOST, { open: id }, (answer) => {
      const failed = chrome.runtime.lastError;
      if (failed) {
        resolve(/not found/i.test(failed.message || "")
          ? "Game Companion is not set up for Brave yet: turn on “Play YouTube links from Brave here” in its Settings → Streams → YouTube."
          : "Game Companion did not answer: " + (failed.message || "unknown error"));
      } else if (!answer || !answer.ok) {
        resolve("Game Companion could not play it: " + ((answer && answer.error) || "no answer"));
      } else {
        resolve("");
      }
    });
  });
}

// Lets this one video open on YouTube itself (until Brave restarts), for
// when Game Companion cannot play it.
async function gcWatchOnYouTube(id) {
  if (!gcValidId(id)) return;
  const ruleId = 1000 + (Date.now() % 100000);
  await chrome.declarativeNetRequest.updateSessionRules({
    addRules: [{
      id: ruleId,
      priority: 2,
      action: { type: "allow" },
      condition: { regexFilter: "^https://www\\.youtube\\.com/watch\\?v=" + id + "$", resourceTypes: ["main_frame"] },
    }],
  });
  location.replace("https://www.youtube.com/watch?v=" + id);
}
