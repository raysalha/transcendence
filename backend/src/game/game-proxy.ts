import { WebSocketServer, WebSocket, type RawData } from "ws";
import type { Server } from "node:http";
import { verifyAccessToken } from "../utils/jwt.js";
import { getActiveSession } from "../utils/session.js";

// WebSocket frame, buffering, and timeout limits.
const MAX_FRAME_BYTES = 16 * 1024;
const MAX_BUFFERED_BYTES = 1024 * 1024;
const MAX_EARLY_MESSAGES = 32;
const MAX_MESSAGES_PER_SECOND = 120;
const AUTH_TIMEOUT_MS = 5000;
const CONNECT_TIMEOUT_MS = 5000;

// Count attached game sockets per user for presence stats.
const attachedGameUsers = new Map<string, number>();
// Track live game sockets per user so account deletion can close them.
const gameClients = new Map<string, Set<WebSocket>>();
// Track live game sockets per session so a revoked session can be closed.
const gameSessionClients = new Map<string, Set<WebSocket>>();

// Count users currently attached to a game.
export function getInGameUserCount(): number {
  return attachedGameUsers.size;
}

// Close every proxied game connection for a user (e.g. after account deletion).
export function disconnectGameUser(userId: string): void {
  const clients = gameClients.get(userId);

  if (!clients) return;

  for (const client of [...clients]) {
    try {
      client.close(1000, "Account deleted");
    } catch {
      client.terminate();
    }
  }
}

// Close every proxied game connection belonging to a revoked session.
export function disconnectGameSession(sessionId: string): void {
  const clients = gameSessionClients.get(sessionId);

  if (!clients) return;

  for (const client of [...clients]) {
    try {
      client.close(1000, "Session revoked");
    } catch {
      client.terminate();
    }
  }
}

// Requests a browser is allowed to send through the proxy.
const CLIENT_REQUESTS = new Set([
  "create_room", "join_room", "get_state", "roll_turn_order", "get_turn_order",
  "roll_dice", "move_player", "choose_path", "use_item", "buy_item",
  "leave_shop", "boo_steal", "leave_boo", "buy_star", "leave_star", "end_turn",
  "set_room_settings", "add_bot", "remove_bot", "update_bot", "set_character",
  "leave_room", "start_game", "minigame_input", "ping",
]);

// Parse a JSON text frame, rejecting binary and malformed payloads.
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

// Proxy authenticated browser WebSockets to the Godot game server.
export function startGameServerProxy(server: Server): void {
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
    let authPending = false;
    let alive = true;
    let rateStartedAt = Date.now();
    let messagesInWindow = 0;
    let gameUserId: string | null = null;
    let gameSessionId: string | null = null;
    let countedInGame = false;
    const pending: string[] = [];
    let connectTimeout: ReturnType<typeof setTimeout> | undefined;
    const authTimeout = setTimeout(() => socket.close(1008, "Authentication required"), AUTH_TIMEOUT_MS);

    // Decrement the in-game user counter for this socket.
    const releaseGameUser = () => {
      if (!countedInGame || !gameUserId) return;
      const userId = gameUserId;
      const next = (attachedGameUsers.get(userId) ?? 1) - 1;
      if (next <= 0) {
        attachedGameUsers.delete(userId);
      } else {
        attachedGameUsers.set(userId, next);
      }
      countedInGame = false;
    };

    // Drop this socket from the per-user and per-session registries.
    const releaseGameSocket = () => {
      if (gameUserId) {
        const sockets = gameClients.get(gameUserId);
        sockets?.delete(socket);
        if (sockets && sockets.size === 0) gameClients.delete(gameUserId);
        gameUserId = null;
      }

      if (gameSessionId) {
        const sockets = gameSessionClients.get(gameSessionId);
        sockets?.delete(socket);
        if (sockets && sockets.size === 0) gameSessionClients.delete(gameSessionId);
        gameSessionId = null;
      }
    };

    // Tear down the upstream connection and per-client state.
    const stopUpstream = () => {
      clearTimeout(authTimeout);
      clearTimeout(connectTimeout);
      clearInterval(heartbeat);
      pending.length = 0;
      releaseGameUser();
      releaseGameSocket();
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

    // Handle authentication, rate limiting, and request forwarding.
    socket.on("message", async (data, binary) => {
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
        if (authPending) return;

        if (message.type !== "authenticate" || typeof message.token !== "string") {
          fail(1008, "Authentication required");
          return;
        }

        const identity = verifyAccessToken(message.token);
        if (!identity) {
          fail(1008, "Invalid or expired token");
          return;
        }

        authPending = true;

        let sessionIsActive = false;
        try {
          sessionIsActive = (await getActiveSession(identity.sessionId, identity.userId)) !== null;
        } catch (error) {
          console.error("Game session check failed:", error);
          authPending = false;
          fail(1011, "Authentication failed");
          return;
        }

        authPending = false;

        if (!sessionIsActive) {
          fail(1008, "Session expired or revoked");
          return;
        }

        if (socket.readyState !== WebSocket.OPEN) {
          fail(1008, "Connection closed");
          return;
        }

        gameUserId = identity.userId;
        gameSessionId = identity.sessionId;

        let sockets = gameClients.get(identity.userId);
        if (!sockets) {
          sockets = new Set();
          gameClients.set(identity.userId, sockets);
        }
        sockets.add(socket);

        let sessionSockets = gameSessionClients.get(identity.sessionId);
        if (!sessionSockets) {
          sessionSockets = new Set();
          gameSessionClients.set(identity.sessionId, sessionSockets);
        }
        sessionSockets.add(socket);

        // Create upstream WebSocket to Godot.
        authenticated = true;
        clearTimeout(authTimeout);
        upstream = new WebSocket(process.env.GODOT_SERVER_URL || "ws://127.0.0.1:9999", {
          handshakeTimeout: CONNECT_TIMEOUT_MS,
          maxPayload: MAX_BUFFERED_BYTES,
        });
        connectTimeout = setTimeout(unavailable, CONNECT_TIMEOUT_MS);

        // Attach the authenticated user to the Godot server.
        upstream.on("open", () => {
          if (socket.readyState !== WebSocket.OPEN) {
            upstream?.terminate();
            return;
          }
          upstream?.send(JSON.stringify({
            type: "attach",
            userId: identity.userId,
            isGuest: identity.isGuest,
          }));
        });

        // Forward Godot replies to the browser.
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
            if (packet.type !== "connected" || packet.userId !== identity.userId) {
              unavailable();
              return;
            }
            attached = true;
            if (!countedInGame && gameUserId) {
              const previous = attachedGameUsers.get(gameUserId) ?? 0;
              attachedGameUsers.set(gameUserId, previous + 1);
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
