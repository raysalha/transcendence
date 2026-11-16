import { WebSocketServer, WebSocket, type RawData } from "ws";
import type { Server } from "node:http";
import { verifyAccessToken } from "../utils/ws-auth.js";

const MAX_FRAME_BYTES = 16 * 1024;
const MAX_BUFFERED_BYTES = 1024 * 1024;
const MAX_EARLY_MESSAGES = 32;
const MAX_MESSAGES_PER_SECOND = 120;
const AUTH_TIMEOUT_MS = 5000;
const CONNECT_TIMEOUT_MS = 5000;

const attachedGameUsers = new Map<string, number>();

export function getInGameUserCount(): number {
  return attachedGameUsers.size;
}

const CLIENT_REQUESTS = new Set([
  "create_room", "join_room", "get_state", "roll_dice", "move_player",
  "choose_path", "use_item", "buy_item", "leave_shop", "buy_star",
  "leave_star", "end_turn", "set_room_settings", "add_bot", "remove_bot",
  "update_bot", "set_character", "leave_room", "start_game", "minigame_input", "ping",
]);

function parseMessage(data: RawData, binary: boolean): Record<string, unknown> | null {
  if (binary) return null; // this is a JSON only club
  try {
    const value: unknown = JSON.parse(data.toString());
    return value !== null && typeof value === "object" && !Array.isArray(value)
      ? value as Record<string, unknown>
      : null;
  } catch {
    return null;
  }
}

export function GameServerProxy(server: Server): void {
  // Socket.IO also handles upgrades on this HTTP server. Only claim our route;
  // a path-filtered WebSocketServer would reject Socket.IO's upgrade with 400.
  const wss = new WebSocketServer({ noServer: true, maxPayload: MAX_FRAME_BYTES });
  server.on("upgrade", (request, socket, head) => {
    if (request.url?.split("?", 1)[0] !== "/game") return;
    wss.handleUpgrade(request, socket, head, (client) => {
      wss.emit("connection", client, request);
    });
  });

  wss.on("connection", (socket) => {
    let upstream: WebSocket | undefined;
    let attached = false;
    let authenticated = false;
    let alive = true;
    let rateStartedAt = Date.now();
    let messagesInWindow = 0;
    let gameUserId: string | null = null;
    let countedInGame = false;
    const pending: string[] = [];
    let connectTimeout: ReturnType<typeof setTimeout> | undefined;
    const authTimeout = setTimeout(() => socket.close(1008, "Authentication required"), AUTH_TIMEOUT_MS);

    const releaseGameUser = () => {
      if (!countedInGame || !gameUserId) return;
      const next = (attachedGameUsers.get(gameUserId) ?? 1) - 1;
      if (next <= 0) attachedGameUsers.delete(gameUserId);
      else attachedGameUsers.set(gameUserId, next);
      countedInGame = false;
    };

    // Cleans up upstream
    const stopUpstream = () => {
      clearTimeout(authTimeout);
      clearTimeout(connectTimeout);
      clearInterval(heartbeat);
      pending.length = 0;
      releaseGameUser();
      if (upstream && upstream.readyState !== WebSocket.CLOSED) upstream.terminate();
    };

    // Closes the client socket with a code/reason and cleans up upstream
    const fail = (code: number, reason: string) => {
      if (socket.readyState === WebSocket.OPEN) socket.close(code, reason);
      stopUpstream();
    };

    // Sends an error to the client (if open) then closes
    const unavailable = () => {
      if (socket.readyState === WebSocket.OPEN) {
        socket.send(JSON.stringify({ type: "error", message: "Game server unavailable" }));
      }
      fail(1011, "Game server unavailable");
    };

    // Forwards a JSON string to Godot web client
    const forward = (text: string) => {
      if (!upstream || upstream.readyState !== WebSocket.OPEN) return;
      if (upstream.bufferedAmount > MAX_BUFFERED_BYTES) {
        fail(1013, "Game server cannot keep up");
        return;
      }
      upstream.send(text);
    };

    // vibe check lol
    const heartbeat = setInterval(() => {
      if (!alive) {
        socket.terminate();
        stopUpstream();
        return;
      }
      alive = false;
      if (socket.readyState === WebSocket.OPEN) socket.ping();
    }, 30000);
    heartbeat.unref();
    socket.on("pong", () => { alive = true; });
    socket.on("close", stopUpstream);
    socket.on("error", stopUpstream);

    socket.on("message", (data, binary) => {
      const now = Date.now();
      if (now - rateStartedAt >= 1000) {
        rateStartedAt = now;
        messagesInWindow = 0;
      }

      if (++messagesInWindow > MAX_MESSAGES_PER_SECOND) {
        fail(1008, "Too many messages");
        return;
      }

      const message = parseMessage(data, binary);
      if (!message || typeof message.type !== "string") {
        fail(1008, "Expected a JSON object with a string type");
        return;
      }

      if (!authenticated) {
        if (message.type !== "authenticate" || typeof message.token !== "string") {
          fail(1008, "Authentication required");
          return;
        }

        const userId = verifyAccessToken(message.token);
        if (!userId) {
          fail(1008, "Invalid or expired token");
          return;
        }

        gameUserId = userId;

        // Create upstream WebSocket to Godot.
        authenticated = true;
        clearTimeout(authTimeout);
        upstream = new WebSocket(process.env.GODOT_SERVER_URL || "ws://127.0.0.1:9999", {
          handshakeTimeout: CONNECT_TIMEOUT_MS,
          maxPayload: MAX_BUFFERED_BYTES,
        });
        connectTimeout = setTimeout(unavailable, CONNECT_TIMEOUT_MS);

        upstream.on("open", () => {
          if (socket.readyState !== WebSocket.OPEN) {
            upstream?.terminate();
            return;
          }
          upstream?.send(JSON.stringify({ type: "attach", userId }));
        });

        upstream.on("message", (reply, replyBinary) => {
          if (socket.readyState !== WebSocket.OPEN) return;
          if (socket.bufferedAmount > MAX_BUFFERED_BYTES) {
            fail(1013, "Client cannot keep up");
            return;
          }
          const packet = parseMessage(reply, replyBinary);
          if (!packet) {
            unavailable();
            return;
          }
          if (!attached) {
            if (packet.type !== "connected" || packet.userId !== userId) {
              unavailable();
              return;
            }
            attached = true;
            if (!countedInGame && gameUserId) {
              attachedGameUsers.set(gameUserId, (attachedGameUsers.get(gameUserId) ?? 0) + 1);
              countedInGame = true;
            }
            clearTimeout(connectTimeout);
            socket.send(reply.toString());
            for (const text of pending.splice(0)) forward(text);
            return;
          }
          socket.send(reply.toString());
        });

        upstream.on("close", (code, reason) => {
          clearTimeout(connectTimeout);
          // Preserve replacement-session closure so the old browser
          // does not repeatedly reconnect and evict the new one.
          if (socket.readyState === WebSocket.OPEN) {
            socket.close(code === 4001 ? 4001 : 1011, code === 4001 ? reason.toString() : "Game server disconnected");
          }
        });

        upstream.on("error", unavailable);

        return;
      }

      if (!CLIENT_REQUESTS.has(message.type)) {
        socket.send(JSON.stringify({ type: "error", message: "Unknown or forbidden request" }));
        return;
      }

      const text = JSON.stringify(message);
      if (attached) {
        forward(text);
      } else if (pending.length < MAX_EARLY_MESSAGES) {
        pending.push(text);
      } else {
        fail(1008, "Too many pending requests");
      }
    });
  });
}
