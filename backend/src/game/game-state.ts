export interface PlayerState {
  userId: string;
  playerNumber: number;

  spaceId: number;

  coins: number;
  stars: number;

  items: string[];

  ready: boolean;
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
