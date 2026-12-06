// On youtube.com itself, a click on a video moves within the page without
// loading a new one, so the redirect rules never see it. Clicks on video
// links load the page instead, and the rules hand it to Game Companion.
let gcOff = false;
chrome.storage.local.get("off", (v) => { gcOff = !!v.off; });
chrome.storage.onChanged.addListener((changes) => {
  if (changes.off) gcOff = !!changes.off.newValue;
});

document.addEventListener("click", (e) => {
  if (gcOff || e.button !== 0 || e.ctrlKey || e.metaKey || e.shiftKey || e.altKey) return;
  const link = e.target instanceof Element ? e.target.closest("a[href]") : null;
  if (!link) return;
  const url = new URL(link.href, location.href);
  const video = (url.pathname === "/watch" && url.searchParams.get("v"))
    || (url.pathname.match(/^\/(?:shorts|live)\/([A-Za-z0-9_-]{11})/) || [])[1];
  if (!/^[A-Za-z0-9_-]{11}$/.test(video || "")) return;
  e.preventDefault();
  e.stopImmediatePropagation();
  location.assign("https://www.youtube.com/watch?v=" + video);
}, true);
