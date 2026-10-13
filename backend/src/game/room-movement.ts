import type { GameRoom } from "./room.js";
import { board } from "./board-data.js";

export function movePlayer(
  room: GameRoom,
  userId: string
): {
  spacesVisited: number[];
  pathOptions: number[] | null;
} | null {
  const player = room.getPlayer(userId);

  if (!player) return null;
  if (!room.gameState.gameStarted || room.gameState.gameOver) return null;
  if (player.playerNumber - 1 !== room.gameState.currentPlayer) return null;
  if (!room.gameState.turnInProgress) return null;
  if (room.playerHasMoved.has(userId)) return null;

  const spacesVisited: number[] = [];
  let currentSpaceId = player.spaceId;

  while ((room.stepsMoved.get(userId) ?? 0) < room.gameState.lastDiceRoll) {
    const space = board.getSpace(currentSpaceId);

    if (!space || space.next.length === 0) {
      break;
    }

    if (space.next.length > 1) {
      room.pendingPathChoice = {
        userId,
        options: space.next,
      };

      return { spacesVisited, pathOptions: space.next };
    }

    currentSpaceId = space.next[0];
    player.spaceId = currentSpaceId;

    spacesVisited.push(currentSpaceId);
    room.stepsMoved.set(userId, (room.stepsMoved.get(userId) ?? 0) + 1);
  }

  room.playerHasMoved.add(userId);

  return { spacesVisited, pathOptions: null };
}

export function choosePath(
  room: GameRoom,
  userId: string,
  spaceId: number
): {
  spacesVisited: number[];
  pathOptions: number[] | null;
} | null {
  const pending = room.pendingPathChoice;
  if (!pending) return null;
  if (pending.userId !== userId) return null;
  if (!pending.options.includes(spaceId)) return null;

  const player = room.getPlayer(userId);
  if (!player) return null;

  room.pendingPathChoice = null;

  player.spaceId = spaceId;

  const spacesVisited = [spaceId];

  room.stepsMoved.set(userId, (room.stepsMoved.get(userId) ?? 0) + 1);

  while ((room.stepsMoved.get(userId) ?? 0) < room.gameState.lastDiceRoll) {
    const space = board.getSpace(player.spaceId);

    if (!space || space.next.length === 0) {
      break;
    }

    if (space.next.length > 1) {
      room.pendingPathChoice = { userId, options: space.next };
      return { spacesVisited, pathOptions: space.next };
    }

    player.spaceId = space.next[0];
    spacesVisited.push(player.spaceId);
    room.stepsMoved.set(userId, (room.stepsMoved.get(userId) ?? 0) + 1);
  }

  room.playerHasMoved.add(userId);

  return { spacesVisited, pathOptions: null };
}
