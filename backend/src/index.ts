import express from "express";
import cors from "cors";
import { prisma } from "./prisma.js";
import authRouter from "./routes/auth.js";
import { requireAuth, type AuthenticatedRequest } from "./middleware/auth.js";
import cookieParser from "cookie-parser";
import { createServer } from "node:http";
import { RoomManager } from "./game/room-manager.js";
import { registerGameSocket } from "./game/game-socket.js";

const app = express();
const roomManager = new RoomManager();

app.use(cors({ origin: "http://localhost:8080", credentials: true }));
app.use(express.json());
app.use(cookieParser());

app.get("/health", async (_req, res) => {
  try {
    await prisma.$queryRaw`SELECT 1`;
    res.json({ status: "ok" });
  } catch (error) {
    console.error(error);
    res.status(500).json({ status: "error" });
  }
});

app.get("/me", requireAuth, (req: AuthenticatedRequest, res) => {
  res.json({ userId: req.userId });
});

app.use("/auth", authRouter);

const server = createServer(app);
registerGameSocket(server, roomManager);

server.listen(3000, () => {
  console.log("Server running on port 3000");
});
