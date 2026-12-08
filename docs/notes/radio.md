# Radio

Moved word for word from CLAUDE.md (2026-11-16); read it before working on this part.

- The radio (`src/radio.rs`): the user's mpv as a child (`--idle`, JSON IPC
  on a socket, `--ytdl=no`, killed with the app through PR_SET_PDEATHSIG);
  `Player::load` refuses any address whose host is not in the station
  list. mpv's volume is cubic: `mpv_volume` maps the bar like a browser.
  A station that plays on none of its addresses is remembered
  (`settings.radio.dead`), greyed and listed last, hidden by the switch
  right of the tabs (`hide_dead`); playing again clears it (MN,
  2026-11-14).

- Station search (MN, 2026-12-08, built like the phone app Miçik): the
  "Find new" tab asks radio-browser.info (`radio::search`, curl off the UI
  thread, the five servers in turn) by name or by tag, 60 results by
  clicks. A result can be played at once; "+ Add" keeps it in
  `settings.radio.own` (with its stream address) and it shows under All
  stations, with ✕ to remove it. The guard lets through only the exact
  stream address of an own or found station, never more of its host.
