// A YouTube page that was asked for: Game Companion plays it, and this tab
// goes back where it was (or closes, when it was opened for the video).
(async () => {
  // Only as a page of its own: framed by another site it does nothing.
  if (window.top !== window) return;
  const id = new URLSearchParams(location.search).get("v");
  const note = document.getElementById("note");
  const youtube = document.getElementById("youtube");
  const failed = await gcPlay(id);
  if (!failed) {
    if (history.length > 1) {
      history.back();
    } else {
      chrome.tabs.getCurrent((tab) => { if (tab) chrome.tabs.remove(tab.id); });
    }
    return;
  }
  note.textContent = failed;
  note.className = "error";
  if (gcValidId(id)) {
    youtube.hidden = false;
    youtube.onclick = () => gcWatchOnYouTube(id);
  }
})();
