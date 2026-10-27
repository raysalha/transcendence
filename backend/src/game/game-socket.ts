// TODO rename to proxy when I feel like refactoring

import { WebSocketServer, WebSocket } from "ws";
import type { Server } from "node:http";
import { verifyAccessToken } from "../utils/ws-auth.js";

const GODOT_SERVER_URL = process.env.GODOT_SERVER_URL || "ws://localhost:9999";

export function registerGameSocket(server: Server): void {
  const wss = new WebSocketServer({ server, path: "/game" });

  wss.on("connection", (socket) => {
    // Browser WebSocket clients cannot set Authorization headers. Authenticate
    // with the first WebSocket frame instead of putting the bearer token in the URL.
    const authTimeout = setTimeout(() => socket.close(1008, "Authentication required"), 5000);
    socket.once("message", (message) => {
      clearTimeout(authTimeout);
      let auth: { type?: string; token?: string };
      try {
        auth = JSON.parse(message.toString());
      } catch {
        socket.close(1008, "Invalid authentication message");
        return;
      }
      if (auth.type !== "authenticate" || typeof auth.token !== "string") {
        socket.close(1008, "Authentication required");
        return;
      }
      const userId = verifyAccessToken(auth.token);
      if (!userId) {
        socket.close(1008, "Invalid or expired token");
        return;
      }

      // Connect to Godot server and proxy all messages
      const godotWs = new WebSocket(GODOT_SERVER_URL);

      godotWs.on("open", () => {
        // Attach this user to the Godot server
        godotWs.send(JSON.stringify({ type: "attach", userId }));
      });

      // Browser -> Godot
      socket.on("message", (msg) => {
        if (godotWs.readyState === WebSocket.OPEN) {
          godotWs.send(msg.toString());
        }
      });

      // Godot -> Browser
      godotWs.on("message", (msg) => {
        if (socket.readyState === WebSocket.OPEN) {
          socket.send(msg.toString());
        }
      });

      const cleanup = () => {
        if (godotWs.readyState === WebSocket.OPEN) {
          godotWs.close();
        }
      };

      socket.on("close", cleanup);
      godotWs.on("close", () => {
        if (socket.readyState === WebSocket.OPEN) {
          socket.close();
        }
      });

      godotWs.on("error", (err) => {
        console.error("Godot server connection error:", err);
        if (socket.readyState === WebSocket.OPEN) {
          socket.send(JSON.stringify({ type: "error", message: "Game server unavailable" }));
        }
      });
    });
  });
}
