import { apiFetchAuth } from "./client";

export interface StatsUser {
  id: string;
  username: string;
  displayName: string | null;
}

export interface MinigameStats {
  id: string;
  name: string;
  icon: string;
  scoreLabel: string;
  scoreUnit: string;
  played: number;
  wins: number;
  bestScore: number | null;
  averageScore: number | null;
  coinsEarned: number;
  lastPlayedAt: string | null;
}

export interface Achievement {
  id: string;
  title: string;
  description: string;
  icon: string;
  category: "MATCH" | "MINIGAME";
  unlocked: boolean;
  unlockedAt: string | null;
}

export interface PlayerStats {
  user: StatsUser;
  overall: {
    matchesPlayed: number;
    wins: number;
    winRate: number;
    bestPlacement: number | null;
    averagePlacement: number | null;
    totalStars: number;
    totalCoins: number;
    minigamesPlayed: number;
    minigameWins: number;
    achievementsUnlocked: number;
    achievementsTotal: number;
  };
  minigames: MinigameStats[];
  achievements: Achievement[];
}

export interface MatchPlayer {
  userId: string;
  playerName: string;
  characterId: number;
  placement: number;
  stars: number;
  coins: number;
  isWinner: boolean;
}

export interface MatchHistoryEntry {
  id: string;
  gameId: string;
  roomId: string;
  endedAt: string;
  durationSeconds: number;
  maxTurns: number;
  totalTurns: number;
  placement: number;
  stars: number;
  coins: number;
  isWinner: boolean;
  players: MatchPlayer[];
}

export interface MinigameHistoryEntry {
  id: string;
  gameId: string;
  minigameId: string;
  roundNumber: number;
  score: number;
  placement: number;
  coinsEarned: number;
  playedAt: string;
}

export interface PlayerHistory {
  user: StatsUser;
  matches: MatchHistoryEntry[];
  minigames: MinigameHistoryEntry[];
}

export interface LeaderboardEntry {
  rank: number;
  user: StatsUser;
  bestScore: number;
  gamesPlayed: number;
}

export interface MinigameLeaderboard {
  minigame: {
    id: string;
    name: string;
    icon: string;
    scoreLabel: string;
    scoreUnit: string;
  };
  entries: LeaderboardEntry[];
  yourBest: number | null;
}

export function fetchPlayerStats(username: string, accessToken: string): Promise<PlayerStats> {
  return apiFetchAuth<PlayerStats>(`/users/${encodeURIComponent(username)}/stats`, accessToken);
}

export function fetchPlayerHistory(
  username: string,
  accessToken: string,
  limit = 20,
): Promise<PlayerHistory> {
  return apiFetchAuth<PlayerHistory>(
    `/users/${encodeURIComponent(username)}/history?limit=${limit}`,
    accessToken,
  );
}

export function fetchMinigameLeaderboard(
  minigameId: string,
  accessToken: string,
  limit = 25,
): Promise<MinigameLeaderboard> {
  return apiFetchAuth<MinigameLeaderboard>(
    `/leaderboards/${encodeURIComponent(minigameId)}?limit=${limit}`,
    accessToken,
  );
}
