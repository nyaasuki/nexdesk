# nexdesk server image: builds hbbs (signal) and hbbr (relay) from this directory.
# Build:  docker build -t nexdesk-server server/
FROM rust:1.97-slim-trixie AS builder
WORKDIR /src
COPY . .
RUN cargo build --release --locked --bin hbbs --bin hbbr \
 && mkdir -p /out \
 && cp target/release/hbbs target/release/hbbr /out/

FROM debian:trixie-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates \
 && rm -rf /var/lib/apt/lists/*
COPY --from=builder /out/hbbs /out/hbbr /usr/local/bin/
# Keys (id_ed25519*) and the SQLite database live here; mount it as a volume.
WORKDIR /data
VOLUME /data
# 21115-21119: signal (TCP/UDP), relay, websocket ports
EXPOSE 21115 21116 21116/udp 21117 21118 21119
CMD ["hbbs"]
