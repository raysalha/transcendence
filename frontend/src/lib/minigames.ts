export interface MinigameTab {
  id: string;
  name: string;
  icon: string;
  scoreLabel: string;
  scoreUnit: string;
}

// Keep this list in sync with backend/src/game/minigames.ts.
export const MINIGAME_TABS: MinigameTab[] = [
  { id: "leaf_leap", name: "Leaf Leap", icon: "🍃", scoreLabel: "Best height", scoreUnit: "yards" },
  { id: "coin_scramble", name: "Coin Scramble", icon: "🪙", scoreLabel: "Best haul", scoreUnit: "coins" },
  { id: "button_mash", name: "Button Mash", icon: "👊", scoreLabel: "Fastest time", scoreUnit: "s" },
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

export function minigameUnit(id: string): string {
  return findMinigameTab(id)?.scoreUnit ?? "points";
}

export function formatMinigameScore(minigameId: string, score: number | null | undefined): string {
  if (score === null || score === undefined) return "—";
  if (minigameId === "button_mash") {
    if (score <= 0) return "—";
    return (score / 1000).toFixed(2);
  }
  return String(score);
}

export function formatMinigameScoreWithUnit(minigameId: string, score: number | null | undefined): string {
  const value = formatMinigameScore(minigameId, score);
  if (value === "—") return value;
  return `${value} ${minigameUnit(minigameId)}`;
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
