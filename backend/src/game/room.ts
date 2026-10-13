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

  hostUserId?: string;

  constructor(id: string) {
    this.id = id;
  }

  setHost(userId: string): void {
    this.hostUserId = userId;
  }

  isHost(userId: string): boolean {
    return this.hostUserId === userId;
  }

  setMaxTurns(turns: number): void {
    if (turns >= 1 && turns <= 99) {
      this.gameState.maxTurns = turns;
    }
  }

  addPlayer(userId: string, socket: WebSocket, isBot = false, botDifficulty = 1, playerName?: string, characterId?: number): boolean {
    if (this.gameState.players.length >= this.maxPlayers) return false;
    if (this.players.has(userId) || this.gameState.players.some((p) => p.userId === userId)) return false;

    const playerNumber = this.gameState.players.length + 1;

    this.players.set(userId, { userId, socket, isBot });

    this.gameState.players.push({
      userId,
      playerNumber,

      spaceId: 0,

      coins: 10,
      stars: 0,

      items: [],

      ready: false,
      isBot,
      botDifficulty,
      playerName: playerName || (isBot ? `Bot ${playerNumber}` : `Player ${playerNumber}`),
      characterId: characterId || playerNumber,
    });

    return true;
  }

  removePlayer(userId: string): void {
    this.players.delete(userId);

    this.gameState.players = this.gameState.players.filter((player) => player.userId !== userId);
    // Reassign player numbers
    this.gameState.players.forEach((player, idx) => {
      player.playerNumber = idx + 1;
    });
  }

  hasPlayer(userId: string): boolean {
    return this.players.has(userId);
  }

  getPlayerCount(): number {
    return this.players.size;
  }

  isFull(): boolean {
    return this.gameState.players.length >= this.maxPlayers;
  }

  getHumanPlayerCount(): number {
    return Array.from(this.players.values()).filter((p) => !p.isBot).length;
  }

  addBot(botDifficulty = 1): PlayerState | null {
    if (this.gameState.players.length >= this.maxPlayers) return null;
    const botIndex = this.gameState.players.filter((p) => p.isBot).length + 1;
    const botUserId = `BOT_${botIndex}_${Date.now().toString().slice(-4)}`;
    const playerNumber = this.gameState.players.length + 1;
    this.players.set(botUserId, { userId: botUserId, socket: null as any, isBot: true });
    const botPlayer: PlayerState = {
      userId: botUserId,
      playerNumber,
      spaceId: 0,
      coins: 10,
      stars: 0,
      items: [],
      ready: true,
      isBot: true,
      botDifficulty: botDifficulty >= 0 && botDifficulty <= 2 ? botDifficulty : 1,
      playerName: `Bot ${playerNumber}`,
      characterId: playerNumber,
    };
    this.gameState.players.push(botPlayer);
    return botPlayer;
  }

  removeBot(botUserId: string): boolean {
    const player = this.gameState.players.find((p) => p.userId === botUserId && p.isBot);
    if (!player) return false;
    this.players.delete(botUserId);
    this.gameState.players = this.gameState.players.filter((p) => p.userId !== botUserId);
    this.gameState.players.forEach((p, idx) => {
      p.playerNumber = idx + 1;
    });
    return true;
  }

  startGame(): boolean {
    if (this.gameState.gameStarted) return false;
    if (this.gameState.players.length === 0) return false;
    this.gameState.gameStarted = true;
    this.gameState.currentPlayer = 0;
    this.gameState.currentTurn = 1;
    this.gameState.turnInProgress = false;
    this.gameState.gameOver = false;
    this.broadcast({ type: "game_starting", roomId: this.id });
    this.broadcastState();
    this.triggerBotTurnIfNeeded();
    return true;
  }

  triggerBotTurnIfNeeded(): void {
    if (this.gameState.gameOver || !this.gameState.gameStarted) return;
    const currentPlayer = this.gameState.players[this.gameState.currentPlayer];
    if (currentPlayer && currentPlayer.isBot) {
      this.executeBotTurn(currentPlayer.userId);
    }
  }

  private botTurnInProgress = false;

  private executeBotTurn(botUserId: string): void {
    if (this.botTurnInProgress) return;
    const player = this.gameState.players.find((p) => p.userId === botUserId);
    if (!player || !player.isBot) return;
    if (player.playerNumber - 1 !== this.gameState.currentPlayer) return;
    if (!this.gameState.gameStarted || this.gameState.gameOver) return;

    this.botTurnInProgress = true;

    const delay = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));
    (async () => {
      try {
        await delay(600);
        const result = this.rollDice(botUserId);
        if (result !== null) {
          const botPlayer = this.gameState.players.find((p) => p.userId === botUserId);
          this.broadcast({
            type: "dice_rolled",
            playerNumber: botPlayer!.playerNumber,
            result,
          });
          this.broadcast({
            type: "event_message",
            message: `Player ${this.gameState.currentPlayer + 1} rolled ${result}!`,
          });
          this.broadcastState();
        }
        await delay(400);
        let moveResult = this.movePlayer(botUserId);
        while (moveResult && moveResult.pathOptions) {
          const options = moveResult.pathOptions;
          if (options.length === 0) break;
          const chosen = options[Math.floor(Math.random() * options.length)];
          const botPlayer = this.gameState.players.find((p) => p.userId === botUserId);
          const chooseRes = this.choosePath(botUserId, chosen);
          if (!chooseRes || !botPlayer) break;
          this.broadcast({
            type: "player_moved",
            playerNumber: botPlayer.playerNumber,
            spacesVisited: chooseRes.spacesVisited,
            finalSpaceId: botPlayer.spaceId,
          });
          if (!chooseRes.pathOptions) {
            const eventMessage = this.resolveLandedSpace(botUserId);
            if (eventMessage) this.broadcast({ type: "event_message", message: eventMessage });
          }
          if (chooseRes.pathOptions) {
            this.broadcast({
              type: "path_choice_required",
              playerNumber: botPlayer.playerNumber,
              options: chooseRes.pathOptions,
            });
          }
          this.broadcastState();
          await delay(400);
          moveResult = this.movePlayer(botUserId);
        }
        const finalBotPlayer = this.gameState.players.find((p) => p.userId === botUserId);
        if (moveResult && finalBotPlayer) {
          this.broadcast({
            type: "player_moved",
            playerNumber: finalBotPlayer.playerNumber,
            spacesVisited: moveResult.spacesVisited,
            finalSpaceId: finalBotPlayer.spaceId,
          });
          if (!moveResult.pathOptions) {
            const eventMessage = this.resolveLandedSpace(botUserId);
            if (eventMessage) this.broadcast({ type: "event_message", message: eventMessage });
          }
          if (moveResult.pathOptions) {
            this.broadcast({
              type: "path_choice_required",
              playerNumber: finalBotPlayer.playerNumber,
              options: moveResult.pathOptions,
            });
          }
          this.broadcastState();
        }
        await delay(600);
        this.endTurn(botUserId);
        if (this.gameState.gameOver) {
          this.broadcast({ type: "game_over" });
        } else {
          this.broadcast({
            type: "turn_changed",
            currentPlayer: this.gameState.currentPlayer,
            currentTurn: this.gameState.currentTurn,
          });
          this.broadcast({
            type: "event_message",
            message: `Player ${this.gameState.currentPlayer + 1}'s turn!`,
          });
        }
        this.broadcastState();
      } catch (e) {
        // ignore
      } finally {
        this.botTurnInProgress = false;
        this.triggerBotTurnIfNeeded();
      }
    })();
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
    if (!this.gameState.turnInProgress && !player.isBot) return false;
    if (!this.gameState.turnInProgress && player.isBot) {
      // Allow bot turns
    } else if (!this.gameState.turnInProgress) return false;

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

  resolveLandedSpace(userId: string): string | null {
    const player = this.getPlayer(userId);
    if (!player) return null;

    const space = board.getSpace(player.spaceId);
    if (!space) return null;

    // These match the automatic offline board-space effects. Star and shop
    // choices stay server-neutral until their online interactions are added.
    switch (space.type) {
      case "blue":
        player.coins += 3;
        return `Player ${player.playerNumber} gained 3 coins!`;
      case "red":
        player.coins = Math.max(0, player.coins - 3);
        return `Player ${player.playerNumber} lost 3 coins!`;
      case "event": {
        const amount = Math.random() < 0.5 ? 5 : 10;
        const gained = Math.random() < 0.7;
        player.coins = gained ? player.coins + amount : Math.max(0, player.coins - amount);
        return gained
          ? `Player ${player.playerNumber} found ${amount} coins!`
          : `Player ${player.playerNumber} lost ${amount} coins!`;
      }
      default:
        return null;
    }
  }

  broadcast(message: object): void {
    const data = JSON.stringify(message);

    for (const player of this.players.values()) {
      if (player.isBot) continue;
      if (player.socket && player.socket.readyState === WebSocket.OPEN) {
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
  socket: WebSocket | null;
  isBot?: boolean;
}
