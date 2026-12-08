import type { Server as HttpServer } from "node:http";
import { Server } from "socket.io";
import { corsSettings } from "./config/origins.js";
import { prisma } from "./prisma.js";
import { addUserSocket, removeUserSocket } from "./presence.js";
import { friendshipWhere } from "./utils/friendships.js";
import { verifyAccessToken } from "./utils/jwt.js";
import { getActiveSession } from "./utils/session.js";

// The live Socket.IO server, used by cleanup when an account is deleted.
export let socketServer: Server | null = null;

// Track live chat sockets per session so a revoked session can be disconnected.
const sessionSockets = new Map<string, Set<string>>();

function addSessionSocket(sessionId: string, socketId: string) {
  let sockets = sessionSockets.get(sessionId);

  if (!sockets) {
    sockets = new Set<string>();
    sessionSockets.set(sessionId, sockets);
  }

  sockets.add(socketId);
}

function removeSessionSocket(sessionId: string, socketId: string) {
  const sockets = sessionSockets.get(sessionId);

  if (!sockets) return;

  sockets.delete(socketId);

  if (sockets.size === 0) {
    sessionSockets.delete(sessionId);
  }
}

// Close every live chat socket belonging to a revoked session.
export function disconnectSessionSockets(sessionId: string): void {
  const sockets = sessionSockets.get(sessionId);

  if (!sockets) return;

  sessionSockets.delete(sessionId);

  for (const socketId of [...sockets]) {
    socketServer?.sockets.sockets.get(socketId)?.disconnect(true);
  }
}

// Attach the authenticated real-time messaging server to the HTTP server.
export function createSocketServer(httpServer: HttpServer) {
  const io = new Server(httpServer, { cors: corsSettings });
  socketServer = io;

  io.use(async (socket, next) => {
    try {
      const token = socket.handshake.auth.token;
      if (!token) return next(new Error("Authentication required"));

      const identity = verifyAccessToken(token);
      if (!identity) return next(new Error("Invalid or expired token"));

      // Guest accounts are read-only visitors and cannot use chat.
      if (identity.isGuest) return next(new Error("Guest accounts cannot use chat"));

      const session = await getActiveSession(identity.sessionId, identity.userId);
      if (!session) return next(new Error("Session expired or revoked"));

      socket.data.userId = identity.userId;
      socket.data.sessionId = identity.sessionId;
      next();
    } catch (error) {
      console.error("Socket authentication failed:", error);
      next(new Error("Authentication failed"));
    }
  });

  // Register presence and message handlers for each socket.
  io.on("connection", (socket) => {
    const userId = socket.data.userId;
    const sessionId = socket.data.sessionId;

    socket.join(`user:${userId}`);
    addUserSocket(userId, socket.id);
    addSessionSocket(sessionId, socket.id);

    socket.on("send_message", async (data) => {
      try {
        const { receiverId, content } = data ?? {};

        if (typeof receiverId !== "string" || typeof content !== "string" || !receiverId.trim() || !content.trim())
          return;

        if (receiverId === userId) return;

        // Only accepted friends can message each other.
        const friendship = await prisma.friendRequest.findFirst({
          where: friendshipWhere(userId, receiverId, "ACCEPTED"),
          select: { id: true },
        });

        if (!friendship) {
          console.warn(`Blocked message: ${userId} attempted to message non-friend ${receiverId}`);
          return;
        }

        // Save the message only after verifying the friendship.
        const message = await prisma.message.create({
          data: {
            senderId: userId,
            receiverId,
            content: content.trim(),
          },
        });

        // Notify both participants.
        io.to(`user:${receiverId}`).emit("new_message", message);
        io.to(`user:${userId}`).emit("new_message", message);
      } catch (error) {
        console.error("Failed to send message:", error);
      }
    });

    // Remove the socket from presence and session tracking.
    socket.on("disconnect", () => {
      removeUserSocket(userId, socket.id);
      removeSessionSocket(sessionId, socket.id);
    });
  });

  return io;
}
