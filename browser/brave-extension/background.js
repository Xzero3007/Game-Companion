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
