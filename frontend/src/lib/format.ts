const MEDALS = ["🥇", "🥈", "🥉"];

// Format a 1-based placement as a medal or #number.
export function placementLabel(placement: number): string {
  return MEDALS[placement - 1] ?? `#${placement}`;
}

// Format a duration in seconds as "Xm Ys" or "Ys".
export function formatDuration(seconds: number): string {
  if (!Number.isFinite(seconds) || seconds <= 0) return "—";

  const minutes = Math.floor(seconds / 60);
  const remainder = Math.round(seconds % 60);
  return minutes > 0 ? `${minutes}m ${remainder}s` : `${remainder}s`;
}

// Format an ISO date as a short local date, or "—" when invalid.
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
