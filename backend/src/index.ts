import cookieParser from "cookie-parser";
import cors from "cors";
import express, { type ErrorRequestHandler } from "express";
import { createServer } from "node:http";
import authRouter from "./routes/auth.js";
import avatarRouter from "./routes/avatar.js";
import friendsRouter from "./routes/friends.js";
import gameResultsRouter from "./routes/game-results.js";
import messagesRouter from "./routes/messages.js";
import statsRouter from "./routes/stats.js";
import surveyRouter from "./routes/survey.js";
import usersRouter from "./routes/users.js";
import { UPLOAD_DIR } from "./config/uploads.js";
import { cleanupExpiredGuestUsers } from "./utils/guests.js";
import { softErrorHandler, softErrors } from "./middleware/soft-errors.js";
import { prisma } from "./prisma.js";
import { startGameServerProxy } from "./game/game-proxy.js";
import { createSocketServer } from "./socket.js";

const app = express();
const server = createServer(app);

const corsSettings = { origin: process.env.FRONTEND_URL, credentials: true };

app.use(cors(corsSettings));

app.use((req, res, next) => {
  const forwardedProto = req.get("x-forwarded-proto")?.split(",")[0]?.trim();
  const host = req.get("host");

  if (forwardedProto === "http" && host) {
    res.redirect(301, `https://${host}${req.originalUrl}`);
    return;
  }

  next();
});

app.use(express.json({ limit: "512kb" }));
app.use(cookieParser());

app.use("/uploads", express.static(UPLOAD_DIR, { maxAge: "7d", immutable: true }));

// The Godot game server consumes real HTTP status codes; browser APIs use soft errors.
app.use(gameResultsRouter);
const gameErrorHandler: ErrorRequestHandler = (error, _req, res, next) => {
  if (res.headersSent) return next(error);
  console.error(error);
  res.status(500).json({ error: "Internal server error" });
};
app.use("/internal", gameErrorHandler);

// Health checks and the game server need real status codes.
app.get("/health", async (_req, res) => {
  try {
    await prisma.$queryRaw`SELECT 1`;
    res.json({ status: "ok" });
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Server unhealthy" });
  }
});

app.use(softErrors);

app.use("/auth", authRouter);
app.use(messagesRouter);
app.use(friendsRouter);
app.use(statsRouter);
app.use(surveyRouter);
app.use(usersRouter);
app.use(avatarRouter);

app.use((_req, res) => {
  res.status(404).json({ error: "Not found" });
});
app.use(softErrorHandler);

createSocketServer(server, corsSettings);
startGameServerProxy(server);

server.listen(3000, () => {
  console.log("Server running on port 3000");

  const sweepGuests = () => {
    cleanupExpiredGuestUsers().catch((error) => {
      console.error("Guest cleanup failed", error);
    });
  };

  sweepGuests();
  setInterval(sweepGuests, 60 * 60 * 1000).unref();
});
