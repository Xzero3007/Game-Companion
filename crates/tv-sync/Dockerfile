# gc-tv-sync: Game Companion's TV sync server, for Unraid (or any Docker).
# Build context: this folder (crates/tv-sync).
# Both base images are pinned by digest: take a new one on purpose, to get
# Debian's and Rust's fixes, never by accident. Both must be the same Debian
# (13, trixie), or the program may miss parts of its C library.
FROM rust:1-slim@sha256:80ef3a39857119e38e07dec5b547e64e0834a0454a94786fd3b4addf82d18f97 AS build
WORKDIR /src
# Cargo.lock is put next to it by the image workflow (the workspace's own);
# without it the newest matching versions are taken.
COPY Cargo.* ./
COPY src ./src
# Built on its own, outside Game Companion's workspace.
RUN printf '\n[workspace]\n' >> Cargo.toml
# Cargo checks every library against the lock file's checksum. Dropping the
# workspace's other packages from it is fine, a new or changed line is not.
RUN if [ -f Cargo.lock ]; then \
      cp Cargo.lock /tmp/tested.lock && cargo fetch && \
      if grep -E '^(version|source|checksum) = ' Cargo.lock | grep -vxFf /tmp/tested.lock; then \
        echo "Cargo.lock does not cover this build" >&2; exit 1; \
      fi; \
    fi
RUN cargo build --release --features server

FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979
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
