import cookieParser from "cookie-parser";
import cors from "cors";
import express from "express";
import jwt from "jsonwebtoken";
import { Server } from "socket.io";
import { createServer } from "node:http";
import authRouter from "./routes/auth.js";
import avatarRouter from "./routes/avatar.js";
import friendsRouter from "./routes/friends.js";
import gameResultsRouter from "./routes/game-results.js";
import messagesRouter from "./routes/messages.js";
import statsRouter from "./routes/stats.js";
import usersRouter from "./routes/users.js";
import { UPLOAD_DIR } from "./config/uploads.js";
import { addUserSocket, removeUserSocket } from "./presence.js";
import { prisma } from "./prisma.js";
import { registerGameSocket } from "./game/game-socket.js";
import { requireAuth, type AuthenticatedRequest } from "./middleware/auth.js";

const JWT_SECRET = process.env.JWT_SECRET ?? "";

if (!JWT_SECRET) {
  throw new Error("JWT_SECRET is not set");
}

const app = express();
const server = createServer(app);

const cors_settings = {
  origin: process.env.FRONTEND_URL,
  credentials: true,
};

const io = new Server(server, { cors: cors_settings });

app.use(cors(cors_settings));
app.use(express.json({ limit: "512kb" }));
app.use(cookieParser());

app.use("/uploads", express.static(UPLOAD_DIR, { maxAge: "7d", immutable: true }));

app.get("/health", async (_req, res) => {
  try {
    await prisma.$queryRaw`SELECT 1`;
    res.json({ status: "ok" });
  } catch (error) {
    console.error(error);
    res.status(500).json({ status: error });
  }
});

app.get("/me", requireAuth, (req: AuthenticatedRequest, res) => {
  res.json({ userId: req.userId, isGuest: req.isGuest === true });
});

app.use("/auth", authRouter);
app.use(gameResultsRouter);
app.use(messagesRouter);
app.use(friendsRouter);
app.use(statsRouter);
app.use(usersRouter);
app.use(avatarRouter);

// Socket.IO authentication
io.use((socket, next) => {
  const token = socket.handshake.auth.token;

  if (!token) {
    return next(new Error("Authentication required"));
  }

  try {
    const payload = jwt.verify(token, JWT_SECRET);

    if (typeof payload === "string" || typeof payload.sub !== "string") {
      return next(new Error("Invalid token"));
    }

    if (payload.isGuest === true) {
      return next(new Error("Guest accounts cannot use chat"));
    }

    socket.data.userId = payload.sub;

    next();
  } catch {
    next(new Error("Invalid or expired token"));
  }
});

// Socket.IO connections
io.on("connection", (socket) => {
  const userId = socket.data.userId;

  socket.join(`user:${userId}`);
  addUserSocket(userId, socket.id);

  socket.on("send_message", async (data) => {
    try {
      const { receiverId, content } = data ?? {};

      if (typeof receiverId !== "string" || typeof content !== "string" || !receiverId.trim() || !content.trim()) {
        return;
      }

      if (receiverId === userId) {
        return;
      }

      // Verify that the sender and receiver are accepted friends.
      const friendship = await prisma.friendRequest.findFirst({
        where: {
          status: "ACCEPTED",
          OR: [
            {
              senderId: userId,
              receiverId,
            },
            {
              senderId: receiverId,
              receiverId: userId,
            },
          ],
        },
        select: {
          id: true,
        },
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

      // Notify the receiver.
      io.to(`user:${receiverId}`).emit("new_message", message);

      // Notify the sender.
      io.to(`user:${userId}`).emit("new_message", message);
    } catch (error) {
      console.error("Failed to send message:", error);
    }
  });

  socket.on("disconnect", () => {
    removeUserSocket(userId, socket.id);
  });
});

registerGameSocket(server);

server.listen(3000, () => {
  console.log("Server running on port 3000");
});
