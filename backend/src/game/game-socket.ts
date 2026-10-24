import { WebSocketServer } from "ws";
import type { Server } from "node:http";
import { verifyAccessToken } from "../utils/ws-auth.js";
import { RoomManager } from "./room-manager.js";
import { GameRoom } from "./room.js";
import { registerCleanup } from "../utils/cleanup.js";

function findPlayerRoom(roomManager: RoomManager, userId: string): GameRoom | undefined {
  for (const room of roomManager.getRooms()) {
    if (room.hasPlayer(userId)) return room;
  }

  return undefined;
}

export function registerGameSocket(server: Server, roomManager: RoomManager): WebSocketServer {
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
      // @ts-expect-error - custom property
      socket.userId = userId;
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
              })
            );
            socket.send(
              JSON.stringify({
                type: "room_state",
                roomId: room.id,
                players: room.getPlayers(),
                hostUserId: room.hostUserId,
              })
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

          case "leave_room": {
            const room = findPlayerRoom(roomManager, userId);
            if (!room) {
              socket.send(JSON.stringify({ type: "error", message: "You are not in a room" }));
              return;
            }

            const leavingRoomId = room.id;
            room.removePlayer(userId);

            if (room.getPlayerCount() === 0) {
              roomManager.deleteRoom(leavingRoomId);
            } else {
              room.broadcast({
                type: "room_state",
                roomId: room.id,
                players: room.getPlayers(),
                hostUserId: room.hostUserId,
              });
            }

            socket.send(JSON.stringify({ type: "left_room" }));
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
            if (room.gameState.players.length < 4) {
              socket.send(JSON.stringify({ type: "error", message: "Need 4 total players (humans + bots) to start" }));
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
            room.triggerBotTurnIfNeeded();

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
        roomManager.removePlayerFromRooms(userId);
      });
    });
  });

  return wss;
}
