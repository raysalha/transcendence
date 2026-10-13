import express from "express";
import cors from "cors";
import { prisma } from "./prisma.js";
import authRouter from "./routes/auth.js";
import { requireAuth, type AuthenticatedRequest } from "./middleware/auth.js";
import cookieParser from "cookie-parser";
import { createServer } from "node:http";
import { WebSocketServer } from "ws";
import { verifyAccessToken } from "./utils/ws-auth.js";
import { RoomManager } from "./game/room-manager.js";

function findPlayerRoom(roomManager: RoomManager, userId: string) {
  for (const room of roomManager.getRooms()) {
    if (room.hasPlayer(userId)) return room;
  }

  return undefined;
}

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
const wss = new WebSocketServer({ server, path: "/game" });

wss.on("connection", (socket, request) => {
  const url = new URL(request.url ?? "", `http://${request.headers.host}`);

  const token = url.searchParams.get("token");
  if (!token) {
    socket.close(1008, "Authentication required");
    return;
  }

  const userId = verifyAccessToken(token);
  if (!userId) {
    socket.close(1008, "Invalid or expired token");
    return;
  }

  console.log(`Game client connected: ${userId}`);
  socket.send(JSON.stringify({ type: "connected", userId }));

  socket.on("message", (message) => {
    try {
      const data = JSON.parse(message.toString());

      switch (data.type) {
        case "create_room": {
          const room = roomManager.createRoom(userId);

          room.addPlayer(userId, socket);

          socket.send(
            JSON.stringify({
              type: "room_created",
              roomId: room.id,
              players: room.getPlayers(),
              hostUserId: room.hostUserId,
            }),
          );
          socket.send(
            JSON.stringify({
              type: "room_state",
              roomId: room.id,
              players: room.getPlayers(),
              hostUserId: room.hostUserId,
            }),
          );

          break;
        }

        case "join_room": {
          if (typeof data.roomId !== "string") {
            socket.send(JSON.stringify({ type: "error", message: "Room ID is required" }));
            return;
          }

          const room = roomManager.getRoom(data.roomId.toUpperCase());

          if (!room) {
            socket.send(JSON.stringify({ type: "error", message: "Room not found" }));
            return;
          }

          if (room.isFull()) {
            socket.send(JSON.stringify({ type: "error", message: "Room is full" }));
            return;
          }

          if (room.hasPlayer(userId)) {
            socket.send(JSON.stringify({ type: "error", message: "You are already in this room" }));
            return;
          }

          room.addPlayer(userId, socket);

          room.broadcast({
            type: "room_state",
            roomId: room.id,
            players: room.getPlayers(),
            hostUserId: room.hostUserId,
          });

          break;
        }

        case "get_state": {
          const room = findPlayerRoom(roomManager, userId);

          if (!room) {
            socket.send(JSON.stringify({ type: "error", message: "You are not in a room" }));
            return;
          }
          socket.send(JSON.stringify({ type: "game_state", state: room.gameState }));

          break;
        }

        case "roll_dice": {
          const room = findPlayerRoom(roomManager, userId);
          if (!room) {
            socket.send(JSON.stringify({ type: "error", message: "You are not in a room" }));
            return;
          }

          const result = room.rollDice(userId);
          if (result === null) {
            socket.send(JSON.stringify({ type: "error", message: "You cannot roll the dice right now" }));
            return;
          }

          room.broadcast({
            type: "dice_rolled",
            playerNumber: room.gameState.players.find((player) => player.userId === userId)!.playerNumber,
            result,
          });

          room.broadcast({
            type: "event_message",
            message: `Player ${room.gameState.currentPlayer + 1} rolled ${result}!`,
          });

          room.broadcastState();

          break;
        }

        case "move_player": {
          const room = findPlayerRoom(roomManager, userId);

          if (!room) {
            socket.send(JSON.stringify({ type: "error", message: "You are not in a room" }));
            return;
          }

          const player = room.gameState.players.find((player) => player.userId === userId);
          const result = room.movePlayer(userId);

          if (!result || !player) {
            socket.send(JSON.stringify({ type: "error", message: "You cannot move right now" }));
            return;
          }

          room.broadcast({
            type: "player_moved",
            playerNumber: player.playerNumber,
            spacesVisited: result.spacesVisited,
            finalSpaceId: player.spaceId,
          });

          if (!result.pathOptions) {
            const eventMessage = room.resolveLandedSpace(userId);
            if (eventMessage) room.broadcast({ type: "event_message", message: eventMessage });
          }

          if (result.pathOptions) {
            room.broadcast({
              type: "path_choice_required",
              playerNumber: player.playerNumber,
              options: result.pathOptions,
            });
          }

          room.broadcastState();

          break;
        }

        case "choose_path": {
          const room = findPlayerRoom(roomManager, userId);

          if (!room) {
            socket.send(JSON.stringify({ type: "error", message: "You are not in a room" }));
            return;
          }

          if (!Number.isInteger(data.spaceId)) {
            socket.send(JSON.stringify({ type: "error", message: "Invalid space ID" }));
            return;
          }

          const player = room.gameState.players.find((player) => player.userId === userId);
          const result = room.choosePath(userId, data.spaceId);

          if (!result || !player) {
            socket.send(JSON.stringify({ type: "error", message: "Invalid path choice" }));
            return;
          }

          room.broadcast({
            type: "player_moved",
            playerNumber: player.playerNumber,
            spacesVisited: result.spacesVisited,
            finalSpaceId: player.spaceId,
          });

          if (!result.pathOptions) {
            const eventMessage = room.resolveLandedSpace(userId);
            if (eventMessage) room.broadcast({ type: "event_message", message: eventMessage });
          }

          if (result.pathOptions) {
            room.broadcast({
              type: "path_choice_required",
              playerNumber: player.playerNumber,
              options: result.pathOptions,
            });
          }

          room.broadcastState();

          break;
        }

        case "set_room_settings": {
          const room = findPlayerRoom(roomManager, userId);
          if (!room) {
            socket.send(JSON.stringify({ type: "error", message: "You are not in a room" }));
            return;
          }
          if (room.hostUserId !== userId) {
            socket.send(JSON.stringify({ type: "error", message: "Only host can change settings" }));
            return;
          }
          if (room.gameState.gameStarted) {
            socket.send(JSON.stringify({ type: "error", message: "Game already started" }));
            return;
          }
          if (typeof data.maxTurns === "number") {
            room.setMaxTurns(data.maxTurns);
          }
          room.broadcast({
            type: "room_state",
            roomId: room.id,
            players: room.getPlayers(),
            hostUserId: room.hostUserId,
          });
          room.broadcastState();
          break;
        }

        case "add_bot": {
          const room = findPlayerRoom(roomManager, userId);
          if (!room) {
            socket.send(JSON.stringify({ type: "error", message: "You are not in a room" }));
            return;
          }
          if (room.hostUserId !== userId) {
            socket.send(JSON.stringify({ type: "error", message: "Only host can add bots" }));
            return;
          }
          if (room.gameState.gameStarted) {
            socket.send(JSON.stringify({ type: "error", message: "Game already started" }));
            return;
          }
          if (room.gameState.players.length >= 4) {
            socket.send(JSON.stringify({ type: "error", message: "Room is full" }));
            return;
          }
          const botDiff = typeof data.botDifficulty === "number" ? data.botDifficulty : 1;
          room.addBot(botDiff);
          room.broadcast({
            type: "room_state",
            roomId: room.id,
            players: room.getPlayers(),
            hostUserId: room.hostUserId,
          });
          break;
        }

        case "remove_bot": {
          const room = findPlayerRoom(roomManager, userId);
          if (!room) {
            socket.send(JSON.stringify({ type: "error", message: "You are not in a room" }));
            return;
          }
          if (room.hostUserId !== userId) {
            socket.send(JSON.stringify({ type: "error", message: "Only host can remove bots" }));
            return;
          }
          if (room.gameState.gameStarted) {
            socket.send(JSON.stringify({ type: "error", message: "Game already started" }));
            return;
          }
          let removed = false;
          if (typeof data.botUserId === "string") {
            removed = room.removeBot(data.botUserId);
          } else if (typeof data.playerNumber === "number") {
            const bot = room.gameState.players.find((p) => p.playerNumber === data.playerNumber && p.isBot);
            if (bot) removed = room.removeBot(bot.userId);
          }
          if (removed) {
            room.broadcast({
              type: "room_state",
              roomId: room.id,
              players: room.getPlayers(),
              hostUserId: room.hostUserId,
            });
          } else {
            socket.send(JSON.stringify({ type: "error", message: "Bot not found" }));
          }
          break;
        }

        case "start_game": {
          const room = findPlayerRoom(roomManager, userId);
          if (!room) {
            socket.send(JSON.stringify({ type: "error", message: "You are not in a room" }));
            return;
          }
          if (room.hostUserId !== userId) {
            socket.send(JSON.stringify({ type: "error", message: "Only host can start the game" }));
            return;
          }
          if (room.gameState.gameStarted) {
            socket.send(JSON.stringify({ type: "error", message: "Game already started" }));
            return;
          }
          if (room.gameState.players.length !== 4) {
            socket.send(JSON.stringify({ type: "error", message: "Not enough players in room" }));
            return;
          }
          const started = room.startGame();
          if (!started) {
            socket.send(JSON.stringify({ type: "error", message: "Cannot start game" }));
          }
          break;
        }

        case "end_turn": {
          const room = findPlayerRoom(roomManager, userId);
          if (!room) {
            socket.send(JSON.stringify({ type: "error", message: "You are not in a room" }));
            return;
          }

          const success = room.endTurn(userId);
          if (!success) {
            socket.send(JSON.stringify({ type: "error", message: "You cannot end the turn right now" }));
            return;
          }

          if (room.gameState.gameOver) {
            room.broadcast({ type: "game_over" });
          } else {
            room.broadcast({
              type: "turn_changed",
              currentPlayer: room.gameState.currentPlayer,
              currentTurn: room.gameState.currentTurn,
            });
            room.broadcast({ type: "event_message", message: `Player ${room.gameState.currentPlayer + 1}'s turn!` });
          }

          room.broadcastState();
          (room as any).triggerBotTurnIfNeeded?.();

          break;
        }

        default:
          socket.send(JSON.stringify({ type: "error", message: `Unknown message type: ${data.type}` }));
      }
    } catch {
      socket.send(JSON.stringify({ type: "error", message: "Invalid message" }));
    }
  });

  socket.on("close", () => {
    console.log(`Game client disconnected: ${userId}`);
    roomManager.removePlayerFromRooms(userId);
  });
});

server.listen(3000, () => {
  console.log("Server running on port 3000");
});
