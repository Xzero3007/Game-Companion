# gc-tv-sync: Game Companion's TV sync server, for Unraid (or any Docker).
# Build context: this folder (crates/tv-sync).
FROM rust:1-slim AS build
WORKDIR /src
# Cargo.lock is put next to it by the image workflow (the workspace's own);
# without it the newest matching versions are taken.
COPY Cargo.* ./
COPY src ./src
# Built on its own, outside Game Companion's workspace.
RUN printf '\n[workspace]\n' >> Cargo.toml && cargo build --release --features server

FROM debian:bookworm-slim
LABEL org.opencontainers.image.source="https://github.com/Xzero3007/Game-Companion" \
      org.opencontainers.image.description="Game Companion's TV sync server" \
      org.opencontainers.image.licenses="GPL-3.0-or-later"
# curl and the CA list: only for the phone apps' updates from GitHub (off
# without GC_TV_SYNC_GITHUB_TOKEN).
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates && rm -rf /var/lib/apt/lists/*
COPY --from=build /src/target/release/gc-tv-sync /usr/local/lib/gc-tv-sync
# The command (also in Unraid's console) runs as PUID:PGID, 99:100 by default.
COPY --chmod=755 start.sh /usr/local/bin/gc-tv-sync
ENV GC_TV_SYNC_DATA=/data GC_TV_SYNC_ADDR=0.0.0.0:8765 PUID=99 PGID=100
VOLUME /data
EXPOSE 8765
ENTRYPOINT ["gc-tv-sync"]
CMD ["serve"]
