export interface PlayerState {
  userId: string;
  playerNumber: number;

  spaceId: number;

  coins: number;
  stars: number;

  items: string[];

  ready: boolean;
  isBot?: boolean;
  botDifficulty?: number; // 0 = easy, 1 = normal, 2 = hard
  playerName?: string;
  characterId?: number;
}

export interface GameState {
  currentPlayer: number;
  currentTurn: number;
  maxTurns: number;

  turnInProgress: boolean;
  gameStarted: boolean;
  gameOver: boolean;

  starSpaceId: number;

  lastDiceRoll: number;

  players: PlayerState[];
}
