import type { Server as HttpServer } from "node:http";
import { Server } from "socket.io";
import { corsSettings } from "./config/origins.js";
import { prisma } from "./prisma.js";
import {
  emitGlobal,
  emitToUser,
  setRealtimeServer,
  userRoom,
} from "./realtime.js";
import {
  addUserSocket,
  getOnlineUserIds,
  removeUserSocket,
} from "./presence.js";
import { friendshipWhere } from "./utils/friendships.js";
import { verifyAccessToken } from "./utils/jwt.js";
import { getActiveSession } from "./utils/session.js";

// The live Socket.IO server, used by cleanup when an account is deleted.
export let socketServer: Server | null = null;

// Track live chat sockets per session so a revoked session can be disconnected.
const sessionSockets = new Map<string, { userId: string; sockets: Set<string> }>();

function addSessionSocket(sessionId: string, socketId: string, userId: string) {
  let entry = sessionSockets.get(sessionId);

  if (!entry) {
    entry = { userId, sockets: new Set<string>() };
    sessionSockets.set(sessionId, entry);
  }

  entry.sockets.add(socketId);
}

function removeSessionSocket(sessionId: string, socketId: string) {
  const entry = sessionSockets.get(sessionId);

  if (!entry) return;

  entry.sockets.delete(socketId);

  if (entry.sockets.size === 0) {
    sessionSockets.delete(sessionId);
  }
}

// Close every live chat socket belonging to a revoked session.
export function disconnectSessionSockets(sessionId: string): void {
  const entry = sessionSockets.get(sessionId);

  if (!entry) return;

  sessionSockets.delete(sessionId);

  // Let the affected tabs log out cleanly before their sockets are dropped.
  emitToUser(entry.userId, "session:revoked", { sessionId });

  for (const socketId of [...entry.sockets]) {
    socketServer?.sockets.sockets.get(socketId)?.disconnect(true);
  }
}

interface SocketProfile {
  id: string;
  username: string;
  displayName: string | null;
  avatarUrl: string | null;
}

// Attach the authenticated real-time messaging server to the HTTP server.
export function createSocketServer(httpServer: HttpServer) {
  const io = new Server(httpServer, { cors: corsSettings });
  socketServer = io;
  setRealtimeServer(io);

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

      const user = await prisma.user.findUnique({
        where: { id: identity.userId },
        select: {
          id: true,
          username: true,
          displayName: true,
          avatarUrl: true,
        },
      });

      if (!user) return next(new Error("User not found"));

      socket.data.userId = identity.userId;
      socket.data.sessionId = identity.sessionId;
      socket.data.profile = {
        id: user.id,
        username: user.username,
        displayName: user.displayName,
        avatarUrl: user.avatarUrl,
      } satisfies SocketProfile;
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

    socket.join(userRoom(userId));

    const becameOnline = addUserSocket(userId, socket.id);
    addSessionSocket(sessionId, socket.id, userId);

    // Give the new client the current presence snapshot and announce the
    // transition when this is the user's first live socket.
    socket.emit("presence:snapshot", { userIds: getOnlineUserIds() });

    if (becameOnline) {
      emitGlobal("presence:update", { userId, isOnline: true });
    }

    // Clients request a snapshot on every connect so a fast handshake can never
    // race the initial push and leave presence empty.
    socket.on("presence:request", () => {
      socket.emit("presence:snapshot", { userIds: getOnlineUserIds() });
    });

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

        // Include the sender's public profile so clients can show a readable
        // notification without another request.
        const payload = {
          ...message,
          sender: socket.data.profile as SocketProfile,
        };

        // Notify both participants.
        io.to(userRoom(receiverId)).emit("new_message", payload);
        io.to(userRoom(userId)).emit("new_message", payload);
      } catch (error) {
        console.error("Failed to send message:", error);
      }
    });

    // Remove the socket from presence and session tracking.
    socket.on("disconnect", () => {
      const becameOffline = removeUserSocket(userId, socket.id);
      removeSessionSocket(sessionId, socket.id);

      if (becameOffline) {
        emitGlobal("presence:update", { userId, isOnline: false });
      }
    });
  });

  return io;
}
