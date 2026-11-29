#!/bin/sh
# Starts gc-tv-sync (the server, or a console command) as PUID:PGID
# (Unraid's nobody:users, 99:100, by default), never as root. A data folder
# Docker made for root is handed to that user first.
set -e
real=/usr/local/lib/gc-tv-sync
if [ "$(id -u)" = 0 ]; then
  uid="${PUID:-99}"
  gid="${PGID:-100}"
  dir="${GC_TV_SYNC_DATA:-/data}"
  mkdir -p "$dir"
  if [ "$(stat -c %u "$dir")" != "$uid" ]; then
    chown -R "$uid:$gid" "$dir"
  fi
  exec setpriv --reuid="$uid" --regid="$gid" --clear-groups "$real" "$@"
fi
exec "$real" "$@"
