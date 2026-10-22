FROM debian:bookworm-slim

RUN apt-get update && \
    apt-get install -y --no-install-recommends ca-certificates && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY game-server.x86_64 /app/game-server

RUN chmod +x /app/game-server

EXPOSE 9999

# Everything after `--` is our flags, Godot's own flags stay before it.
ENTRYPOINT ["/app/game-server", "--headless", "--"]
CMD ["--port=9999"]
