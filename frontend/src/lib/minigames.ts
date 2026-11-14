export interface MinigameTab {
  id: string;
  name: string;
  icon: string;
  scoreUnit: string;
}

// Keep this list in sync with backend/src/game/minigames.ts.
export const MINIGAME_TABS: MinigameTab[] = [
  { id: "leaf_leap", name: "Leaf Leap", icon: "🍃", scoreUnit: "yards" },
  { id: "coin_scramble", name: "Coin Scramble", icon: "🪙", scoreUnit: "coins" },
  { id: "button_mash", name: "Button Mash", icon: "👊", scoreUnit: "presses" },
];

export function findMinigameTab(id: string): MinigameTab | undefined {
  return MINIGAME_TABS.find((minigame) => minigame.id === id);
}

export function minigameName(id: string): string {
  return findMinigameTab(id)?.name ?? id;
}

export function minigameIcon(id: string): string {
  return findMinigameTab(id)?.icon ?? "🎮";
}

export function minigameScoreUnit(id: string): string {
  return findMinigameTab(id)?.scoreUnit ?? "points";
}

export function formatDate(value: string | null): string {
  if (!value) return "—";

  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return "—";

  return date.toLocaleDateString(undefined, {
    year: "numeric",
    month: "short",
    day: "numeric",
  });
}
