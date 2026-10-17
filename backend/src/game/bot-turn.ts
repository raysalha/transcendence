import type { GameRoom } from "./room.js";

const BOT_DICE_MS = 900;
const BOT_SPACE_MS = 1000;
const BOT_FORK_THINK_MS = 800;
const BOT_TURN_END_MS = 900;

const moveDelay = (spaces: number) => Math.max(250, spaces * BOT_SPACE_MS + 100);

export async function executeBotTurn(room: GameRoom, botUserId: string): Promise<void> {
  const player = room.gameState.players.find((p) => p.userId === botUserId);
  if (!player || !player.isBot) return;
  if (player.playerNumber - 1 !== room.gameState.currentPlayer) return;
  if (!room.gameState.gameStarted || room.gameState.gameOver) return;

  room.botTurnInProgress = true;

  const delay = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

  try {
    await delay(BOT_DICE_MS);

    const result = room.rollDice(botUserId);
    if (result !== null) {
      const botPlayer = room.gameState.players.find((p) => p.userId === botUserId);
      room.broadcast({
        type: "dice_rolled",
        playerNumber: botPlayer!.playerNumber,
        result,
      });
      room.broadcast({
        type: "event_message",
        message: `Player ${room.gameState.currentPlayer + 1} rolled ${result}!`,
      });
      room.broadcastState();
    }

    await delay(BOT_DICE_MS);
    let moveResult = room.movePlayer(botUserId);

    while (moveResult && moveResult.pathOptions) {
      const options = moveResult.pathOptions;
      if (options.length === 0) break;

      const botPlayer = room.gameState.players.find((p) => p.userId === botUserId);
      if (!botPlayer) break;

      if (moveResult.spacesVisited.length > 0) {
        room.broadcast({
          type: "player_moved",
          playerNumber: botPlayer.playerNumber,
          spacesVisited: moveResult.spacesVisited,
          finalSpaceId: botPlayer.spaceId,
        });
        room.broadcastState();
        await delay(moveDelay(moveResult.spacesVisited.length));
      }

      room.broadcast({
        type: "path_choice_required",
        playerNumber: botPlayer.playerNumber,
        options,
      });
      room.broadcastState();
      await delay(BOT_FORK_THINK_MS);

      const chosen = options[Math.floor(Math.random() * options.length)];
      const chooseRes = room.choosePath(botUserId, chosen);
      if (!chooseRes) break;

      const movedBotPlayer = room.gameState.players.find((p) => p.userId === botUserId);
      if (movedBotPlayer && chooseRes.spacesVisited.length > 0) {
        room.broadcast({
          type: "player_moved",
          playerNumber: movedBotPlayer.playerNumber,
          spacesVisited: chooseRes.spacesVisited,
          finalSpaceId: movedBotPlayer.spaceId,
        });
        if (!chooseRes.pathOptions) {
          const eventMessage = room.resolveLandedSpace(botUserId);
          if (eventMessage) room.broadcast({ type: "event_message", message: eventMessage });
        }
        if (chooseRes.pathOptions) {
          room.broadcast({
            type: "path_choice_required",
            playerNumber: movedBotPlayer.playerNumber,
            options: chooseRes.pathOptions,
          });
        }
        room.broadcastState();
      }

      await delay(
        moveDelay(chooseRes.spacesVisited.length) +
          (chooseRes.pathOptions ? BOT_FORK_THINK_MS : 0)
      );

      if (!chooseRes.pathOptions) {
        moveResult = null;
      } else {
        moveResult = room.movePlayer(botUserId);
      }
    }

    const finalBotPlayer = room.gameState.players.find((p) => p.userId === botUserId);
    if (moveResult && finalBotPlayer) {
      room.broadcast({
        type: "player_moved",
        playerNumber: finalBotPlayer.playerNumber,
        spacesVisited: moveResult.spacesVisited,
        finalSpaceId: finalBotPlayer.spaceId,
      });
      if (!moveResult.pathOptions) {
        const eventMessage = room.resolveLandedSpace(botUserId);
        if (eventMessage) room.broadcast({ type: "event_message", message: eventMessage });
      }
      if (moveResult.pathOptions) {
        room.broadcast({
          type: "path_choice_required",
          playerNumber: finalBotPlayer.playerNumber,
          options: moveResult.pathOptions,
        });
      }
      room.broadcastState();
      await delay(moveDelay(moveResult.spacesVisited.length) + BOT_TURN_END_MS);
    } else {
      await delay(BOT_TURN_END_MS);
    }

    room.endTurn(botUserId);
    if (room.gameState.gameOver) {
      room.broadcast({ type: "game_over" });
    } else {
      room.broadcast({
        type: "turn_changed",
        currentPlayer: room.gameState.currentPlayer,
        currentTurn: room.gameState.currentTurn,
      });
      room.broadcast({
        type: "event_message",
        message: `Player ${room.gameState.currentPlayer + 1}'s turn!`,
      });
    }
    room.broadcastState();
  } catch (e) {
    // ignore
  } finally {
    room.botTurnInProgress = false;
    room.triggerBotTurnIfNeeded();
  }
}
