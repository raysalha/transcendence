FROM debian:bookworm-slim

WORKDIR /app

ENV XDG_DATA_HOME=/tmp/godot-garbage

COPY --chmod=755 build/server/game-server.x86_64 /app/game-server

USER 65532:65532

EXPOSE 9999

# Everything after `--` is our flags, Godot's own flags stay before it.
ENTRYPOINT ["/app/game-server", "--headless", "--"]
CMD ["--bind=0.0.0.0", "--port=9999"]
