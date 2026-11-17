import type { Server as HttpServer } from "node:http";
import { Server } from "socket.io";
import { prisma } from "./prisma.js";
import { addUserSocket, removeUserSocket } from "./presence.js";
import { friendshipWhere } from "./utils/friendships.js";
import { verifyAccessToken } from "./utils/jwt.js";

// The live Socket.IO server, used by cleanup when an account is deleted.
export let socketServer: Server | null = null;

// CORS settings shared by Express and Socket.IO.
interface SocketServerOptions {
  origin: string | undefined;
  credentials: boolean;
}

// Attach the authenticated real-time messaging server to the HTTP server.
export function createSocketServer(httpServer: HttpServer, cors: SocketServerOptions) {
  const io = new Server(httpServer, { cors });
  socketServer = io;

  io.use((socket, next) => {
    const token = socket.handshake.auth.token;
    if (!token) return next(new Error("Authentication required"));

    const identity = verifyAccessToken(token);
    if (!identity) return next(new Error("Invalid or expired token"));

    // Guest accounts are read-only visitors and cannot use chat.
    if (identity.isGuest) return next(new Error("Guest accounts cannot use chat"));

    socket.data.userId = identity.userId;
    next();
  });

  // Register presence and message handlers for each socket.
  io.on("connection", (socket) => {
    const userId = socket.data.userId;

    socket.join(`user:${userId}`);
    addUserSocket(userId, socket.id);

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

    // Remove the socket from presence tracking.
    socket.on("disconnect", () => {
      removeUserSocket(userId, socket.id);
    });
  });

  return io;
}
