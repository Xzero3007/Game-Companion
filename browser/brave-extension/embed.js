// An embedded YouTube video: its picture and a button; only a click hands
// it to Game Companion (YouTube's own player never loads).
const id = new URLSearchParams(location.search).get("v");
const play = document.getElementById("play");
const note = document.getElementById("note");
if (gcValidId(id)) {
  document.body.style.backgroundImage = "url(https://i.ytimg.com/vi/" + id + "/hqdefault.jpg)";
} else {
  play.disabled = true;
}
play.addEventListener("click", async () => {
  play.disabled = true;
  const failed = await gcPlay(id);
  note.hidden = false;
  note.textContent = failed || "Playing in Game Companion";
  note.className = failed ? "error" : "";
  play.disabled = false;
});
