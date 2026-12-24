// The button turns the hand-off off and on again (the YouTube rules and
// the link catcher on youtube.com); OFF shows on the button while off.
importScripts("common.js");

async function showState() {
  const { off } = await chrome.storage.local.get("off");
  await chrome.action.setBadgeText({ text: off ? "OFF" : "" });
  await chrome.action.setBadgeBackgroundColor({ color: "#e0a526" });
  await chrome.action.setTitle({
    title: off ? "Game Companion: YouTube links stay in Brave (click to turn on)"
               : "Game Companion: YouTube links play there (click to turn off)",
  });
}

chrome.action.onClicked.addListener(async () => {
  const { off } = await chrome.storage.local.get("off");
  const now = !off;
  await chrome.storage.local.set({ off: now });
  await chrome.declarativeNetRequest.updateEnabledRulesets(
    now ? { disableRulesetIds: ["youtube"] } : { enableRulesetIds: ["youtube"] });
  await showState();
});

chrome.runtime.onStartup.addListener(showState);
chrome.runtime.onInstalled.addListener(showState);

// PoE 2 builds (builds.js): handed to Game Companion's host; a page the
// planner opened for an update closes again once it was taken.
chrome.runtime.onMessage.addListener((message, sender, reply) => {
  // Whether Game Companion's planner really asked with this token: only
  // then the page acts by itself (a link with a made-up token does not).
  if (message && typeof message.gcAsked === "string" && sender.tab) {
    chrome.runtime.sendNativeMessage(GC_HOST, { asked: message.gcAsked }, (answer) => {
      reply(!chrome.runtime.lastError && !!answer && answer.asked === true);
    });
    return true;
  }
  const build = message && message.gcBuild;
  if (!build || !sender.tab) return false;
  chrome.runtime.sendNativeMessage(GC_HOST, { build: build }, (answer) => {
    const failed = chrome.runtime.lastError;
    if (failed) { reply({ ok: false, error: failed.message || "unknown error" }); return; }
    reply(answer || { ok: false, error: "no answer" });
    if (answer && answer.ok && answer.asked === true) chrome.tabs.remove(sender.tab.id).catch(() => {});
  });
  return true;
});
