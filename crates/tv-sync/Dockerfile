# gc-tv-sync: Game Companion's TV sync server, for Unraid (or any Docker).
# Build context: this folder (crates/tv-sync).
FROM rust:1-slim AS build
WORKDIR /src
COPY Cargo.toml ./
COPY src ./src
# Built on its own, outside Game Companion's workspace.
RUN printf '\n[workspace]\n' >> Cargo.toml && cargo build --release --features server

FROM debian:bookworm-slim
RUN useradd --system --uid 99 --gid 100 --no-create-home tvsync || true
COPY --from=build /src/target/release/gc-tv-sync /usr/local/bin/gc-tv-sync
ENV GC_TV_SYNC_DATA=/data GC_TV_SYNC_ADDR=0.0.0.0:8765
VOLUME /data
EXPOSE 8765
USER 99:100
ENTRYPOINT ["gc-tv-sync"]
CMD ["serve"]
