import { WebSocket } from "ws";
import type { GameState, PlayerState } from "./game-state.js";
import { board } from "./board-data.js";

export class GameRoom {
  readonly id: string;
  readonly maxPlayers = 4;

  private players = new Map<string, RoomPlayer>();
  private playerHasMoved = new Set<string>();
  private stepsMoved = new Map<string, number>();

  private pendingPathChoice: {
    userId: string;
    options: number[];
  } | null = null;

  readonly gameState: GameState = {
    currentPlayer: 0,
    currentTurn: 1,
    maxTurns: 20,

    turnInProgress: false,
    gameStarted: false,
    gameOver: false,

    starSpaceId: 4,

    lastDiceRoll: 0,

    players: [],
  };

  constructor(id: string) {
    this.id = id;
  }

  addPlayer(userId: string, socket: WebSocket): boolean {
    if (this.players.size >= this.maxPlayers) return false;
    if (this.players.has(userId)) return false;

    const playerNumber = this.players.size + 1;

    this.players.set(userId, { userId, socket });

    this.gameState.players.push({
      userId,
      playerNumber,

      spaceId: 0,

      coins: 10,
      stars: 0,

      items: [],

      ready: false,
    });

    return true;
  }

  removePlayer(userId: string): void {
    this.players.delete(userId);

    this.gameState.players = this.gameState.players.filter((player) => player.userId !== userId);
  }

  hasPlayer(userId: string): boolean {
    return this.players.has(userId);
  }

  getPlayerCount(): number {
    return this.players.size;
  }

  isFull(): boolean {
    return this.players.size >= this.maxPlayers;
  }

  getPlayers() {
    return this.gameState.players;
  }

  getPlayer(userId: string): PlayerState | undefined {
    return this.gameState.players.find((player) => player.userId === userId);
  }

  rollDice(userId: string): number | null {
    const player = this.getPlayer(userId);

    if (!player) return null;
    if (!this.gameState.gameStarted) return null;
    if (this.gameState.gameOver) return null;
    if (player.playerNumber - 1 !== this.gameState.currentPlayer) return null;
    if (this.gameState.turnInProgress) return null;

    const result = Math.floor(Math.random() * 6) + 1;

    this.gameState.lastDiceRoll = result;
    this.gameState.turnInProgress = true;
    this.stepsMoved.set(userId, 0);

    return result;
  }

  movePlayer(userId: string): {
    spacesVisited: number[];
    pathOptions: number[] | null;
  } | null {
    const player = this.getPlayer(userId);

    if (!player) return null;
    if (!this.gameState.gameStarted || this.gameState.gameOver) return null;
    if (player.playerNumber - 1 !== this.gameState.currentPlayer) return null;
    if (!this.gameState.turnInProgress) return null;
    if (this.playerHasMoved.has(userId)) return null;

    const spacesVisited: number[] = [];
    let currentSpaceId = player.spaceId;

    while ((this.stepsMoved.get(userId) ?? 0) < this.gameState.lastDiceRoll) {
      const space = board.getSpace(currentSpaceId);

      if (!space || space.next.length === 0) {
        break;
      }

      if (space.next.length > 1) {
        this.pendingPathChoice = {
          userId,
          options: space.next,
        };

        return { spacesVisited, pathOptions: space.next };
      }

      currentSpaceId = space.next[0];
      player.spaceId = currentSpaceId;

      spacesVisited.push(currentSpaceId);
      this.stepsMoved.set(userId, (this.stepsMoved.get(userId) ?? 0) + 1);
    }

    this.playerHasMoved.add(userId);

    return { spacesVisited, pathOptions: null };
  }

  choosePath(
    userId: string,
    spaceId: number,
  ): {
    spacesVisited: number[];
    pathOptions: number[] | null;
  } | null {
    const pending = this.pendingPathChoice;
    if (!pending) return null;
    if (pending.userId !== userId) return null;
    if (!pending.options.includes(spaceId)) return null;

    const player = this.getPlayer(userId);
    if (!player) return null;

    this.pendingPathChoice = null;

    player.spaceId = spaceId;

    const spacesVisited = [spaceId];

    this.stepsMoved.set(userId, (this.stepsMoved.get(userId) ?? 0) + 1);

    while ((this.stepsMoved.get(userId) ?? 0) < this.gameState.lastDiceRoll) {
      const space = board.getSpace(player.spaceId);

      if (!space || space.next.length === 0) {
        break;
      }

      if (space.next.length > 1) {
        this.pendingPathChoice = { userId, options: space.next };
        return { spacesVisited, pathOptions: space.next };
      }

      player.spaceId = space.next[0];
      spacesVisited.push(player.spaceId);
      this.stepsMoved.set(userId, (this.stepsMoved.get(userId) ?? 0) + 1);
    }

    this.playerHasMoved.add(userId);

    return { spacesVisited, pathOptions: null };
  }

  endTurn(userId: string): boolean {
    const player = this.getPlayer(userId);

    if (!player) return false;
    if (!this.gameState.gameStarted) return false;
    if (this.gameState.gameOver) return false;
    if (player.playerNumber - 1 !== this.gameState.currentPlayer) return false;
    if (!this.gameState.turnInProgress) return false;

    this.playerHasMoved.delete(userId);
    this.stepsMoved.delete(userId);

    this.gameState.currentPlayer++;

    if (this.gameState.currentPlayer >= this.gameState.players.length) {
      this.gameState.currentPlayer = 0;
      this.gameState.currentTurn++;
    }

    this.gameState.lastDiceRoll = 0;
    this.gameState.turnInProgress = false;

    if (this.gameState.currentTurn > this.gameState.maxTurns) {
      this.gameState.gameOver = true;
    }

    return true;
  }

  broadcast(message: object): void {
    const data = JSON.stringify(message);

    for (const player of this.players.values()) {
      if (player.socket.readyState === WebSocket.OPEN) {
        player.socket.send(data);
      }
    }
  }

  broadcastState(): void {
    this.broadcast({ type: "game_state", state: this.gameState });
  }
}

interface RoomPlayer {
  userId: string;
  socket: WebSocket;
}
