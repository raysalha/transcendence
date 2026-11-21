export interface MinigameDefinition {
  id: string;
  name: string;
  icon: string;
  scoreLabel: string;
  scoreUnit: string;
}

// Keep this list in sync with godot-game/scripts/core/minigame_catalog.gd.
export const MINIGAMES: MinigameDefinition[] = [
  {
    id: "leaf_leap",
    name: "Leaf Leap",
    icon: "🍃",
    scoreLabel: "Best height",
    scoreUnit: "yards",
  },
  {
    id: "coin_scramble",
    name: "Coin Scramble",
    icon: "🪙",
    scoreLabel: "Best haul",
    scoreUnit: "coins",
  },
  {
    id: "button_mash",
    name: "Button Mash",
    icon: "👊",
    scoreLabel: "Fastest time",
    scoreUnit: "s",
  },
  {
    id: "speed_hockey",
    name: "Speed Hockey",
    icon: "🏒",
    scoreLabel: "Most goals",
    scoreUnit: "goals",
  },
  {
    id: "pushy_penguins",
    name: "Minesweeper",
    icon: "💣",
    scoreLabel: "Best finish",
    scoreUnit: "pts",
  },
];

export const MINIGAME_IDS = MINIGAMES.map((minigame) => minigame.id);

export function isMinigameId(value: string): boolean {
  return MINIGAME_IDS.includes(value);
}

export function findMinigame(value: string): MinigameDefinition | undefined {
  return MINIGAMES.find((minigame) => minigame.id === value);
}
