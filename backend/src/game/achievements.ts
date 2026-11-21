import type { Prisma, PrismaClient } from "@prisma/client";
import { MINIGAMES } from "./minigames.js";

export type AchievementCategory = "MATCH" | "MINIGAME";

export interface AchievementDefinition {
  id: string;
  title: string;
  description: string;
  icon: string;
  category: AchievementCategory;
}

export interface AchievementContext {
  player: {
    placement: number;
    stars: number;
    coins: number;
    isWinner: boolean;
  };
  secondPlaceStars: number | null;
  maxTurns: number;
  humanPlayerCount: number;
  matchMinigames: Array<{
    minigameId: string;
    placement: number;
    score: number;
  }>;
  totals: {
    matches: number;
    wins: number;
  };
  minigameTotals: {
    played: number;
    wins: number;
  };
  minigameWinsById: Record<string, number>;
  bestScores: Record<string, number>;
}

interface Achievement extends AchievementDefinition {
  check: (context: AchievementContext) => boolean;
}

function bestScore(context: AchievementContext, minigameId: string): number {
  return context.bestScores[minigameId] ?? 0;
}

function minigameWins(context: AchievementContext, minigameId: string): number {
  return context.minigameWinsById[minigameId] ?? 0;
}

export const ACHIEVEMENTS: Achievement[] = [
  // ── Board game ────────────────────────────────────────────────────────────
  {
    id: "first_match",
    title: "First Steps",
    description: "Play your first online match.",
    icon: "🎲",
    category: "MATCH",
    check: (context) => context.totals.matches >= 1,
  },
  {
    id: "first_win",
    title: "First Crown",
    description: "Win your first online match.",
    icon: "👑",
    category: "MATCH",
    check: (context) => context.totals.wins >= 1,
  },
  {
    id: "ten_matches",
    title: "Party Regular",
    description: "Play 10 online matches.",
    icon: "🥳",
    category: "MATCH",
    check: (context) => context.totals.matches >= 10,
  },
  {
    id: "fifty_matches",
    title: "Board Veteran",
    description: "Play 50 online matches.",
    icon: "🎩",
    category: "MATCH",
    check: (context) => context.totals.matches >= 50,
  },
  {
    id: "ten_wins",
    title: "Champion",
    description: "Win 10 online matches.",
    icon: "🏆",
    category: "MATCH",
    check: (context) => context.totals.wins >= 10,
  },
  {
    id: "three_stars",
    title: "Star Power",
    description: "Finish a match with at least 3 stars.",
    icon: "⭐",
    category: "MATCH",
    check: (context) => context.player.stars >= 3,
  },
  {
    id: "coin_tycoon",
    title: "Coin Tycoon",
    description: "Finish a match with at least 75 coins.",
    icon: "💰",
    category: "MATCH",
    check: (context) => context.player.coins >= 75,
  },
  {
    id: "down_and_out",
    title: "Down and Out",
    description: "Finish a match with 0 coins.",
    icon: "🪙",
    category: "MATCH",
    check: (context) => context.player.coins <= 0,
  },
  {
    id: "photo_finish",
    title: "Photo Finish",
    description: "Win a match on the coin tiebreaker.",
    icon: "📸",
    category: "MATCH",
    check: (context) =>
      context.player.isWinner && context.secondPlaceStars !== null && context.secondPlaceStars === context.player.stars,
  },
  {
    id: "landslide",
    title: "Landslide",
    description: "Win a match with 3+ more stars than second place.",
    icon: "🏔️",
    category: "MATCH",
    check: (context) =>
      context.player.isWinner &&
      context.secondPlaceStars !== null &&
      context.player.stars - context.secondPlaceStars >= 3,
  },
  {
    id: "full_house",
    title: "Full House",
    description: "Finish a match with 4 human players.",
    icon: "🎉",
    category: "MATCH",
    check: (context) => context.humanPlayerCount >= 4,
  },

  // ── Minigames ─────────────────────────────────────────────────────────────
  {
    id: "minigame_winner",
    title: "Minigame Winner",
    description: "Win any minigame.",
    icon: "🎮",
    category: "MINIGAME",
    check: (context) => context.minigameTotals.wins >= 1,
  },
  {
    id: "minigame_ten_wins",
    title: "Minigame Machine",
    description: "Win 10 minigames.",
    icon: "🕹️",
    category: "MINIGAME",
    check: (context) => context.minigameTotals.wins >= 10,
  },
  {
    id: "all_rounder",
    title: "All-Rounder",
    description: "Win at least once in every minigame.",
    icon: "🔄",
    category: "MINIGAME",
    check: (context) => MINIGAMES.every((minigame) => minigameWins(context, minigame.id) >= 1),
  },
  {
    id: "minigame_sweep",
    title: "Minigame Sweep",
    description: "Win 3 or more minigames in a single match.",
    icon: "🧹",
    category: "MINIGAME",
    check: (context) => context.matchMinigames.filter((result) => result.placement === 1).length >= 3,
  },
  {
    id: "leaf_leap_50",
    title: "Leaf Rookie",
    description: "Score 50+ yards in Leaf Leap.",
    icon: "🍃",
    category: "MINIGAME",
    check: (context) => bestScore(context, "leaf_leap") >= 50,
  },
  {
    id: "leaf_leap_120",
    title: "Leaf Ace",
    description: "Score 120+ yards in Leaf Leap.",
    icon: "🐸",
    category: "MINIGAME",
    check: (context) => bestScore(context, "leaf_leap") >= 120,
  },
  {
    id: "coin_scramble_15",
    title: "Coin Rookie",
    description: "Collect 15+ coins in Coin Scramble.",
    icon: "🪙",
    category: "MINIGAME",
    check: (context) => bestScore(context, "coin_scramble") >= 15,
  },
  {
    id: "coin_scramble_30",
    title: "Coin Ace",
    description: "Collect 30+ coins in Coin Scramble.",
    icon: "💰",
    category: "MINIGAME",
    check: (context) => bestScore(context, "coin_scramble") >= 30,
  },
  {
    id: "button_mash_10",
    title: "Mash Rookie",
    description: "Finish Button Mash in 10 seconds or less.",
    icon: "👊",
    category: "MINIGAME",
    check: (context) => {
      const score = bestScore(context, "button_mash");
      return score > 0 && score <= 10000;
    },
  },
  {
    id: "button_mash_win",
    title: "Mash Champion",
    description: "Win a round of Button Mash.",
    icon: "🥊",
    category: "MINIGAME",
    check: (context) => minigameWins(context, "button_mash") >= 1,
  },
  {
    id: "speed_hockey_win",
    title: "Puck Champion",
    description: "Win a round of Speed Hockey.",
    icon: "🏒",
    category: "MINIGAME",
    check: (context) => minigameWins(context, "speed_hockey") >= 1,
  },
  {
    id: "speed_hockey_hat_trick",
    title: "Hat Trick",
    description: "Score 3 goals in a round of Speed Hockey.",
    icon: "🎩",
    category: "MINIGAME",
    check: (context) => bestScore(context, "speed_hockey") >= 3,
  },
  {
    id: "speed_hockey_five_wins",
    title: "Puck Legend",
    description: "Win 5 rounds of Speed Hockey.",
    icon: "🥇",
    category: "MINIGAME",
    check: (context) => minigameWins(context, "speed_hockey") >= 5,
  },
  {
    id: "pushy_penguins_win",
    title: "Last Penguin Standing",
    description: "Finish 1st in Minesweeper.",
    icon: "🐧",
    category: "MINIGAME",
    check: (context) => minigameWins(context, "pushy_penguins") >= 1,
  },
  {
    id: "pushy_penguins_three_wins",
    title: "Penguin Dynamo",
    description: "Finish 1st in Minesweeper 3 times.",
    icon: "❄️",
    category: "MINIGAME",
    check: (context) => minigameWins(context, "pushy_penguins") >= 3,
  },
  {
    id: "pushy_penguins_ten_wins",
    title: "Penguin Legend",
    description: "Finish 1st in Minesweeper 10 times.",
    icon: "🏆",
    category: "MINIGAME",
    check: (context) => minigameWins(context, "pushy_penguins") >= 10,
  },
];

type DatabaseClient = PrismaClient | Prisma.TransactionClient;

export async function evaluateAchievements(db: DatabaseClient, userId: string, matchId: string): Promise<string[]> {
  const playerRow = await db.gameMatchPlayer.findFirst({
    where: { matchId, userId },
    include: {
      match: {
        include: {
          players: {
            orderBy: { placement: "asc" },
          },
        },
      },
    },
  });

  if (!playerRow) return [];

  const [matchMinigames, matches, wins, minigamePlayed, minigameWins, minigameWinGroups, minigameBestGroups] =
    await Promise.all([
      db.minigameResult.findMany({
        where: { matchId, userId },
        select: { minigameId: true, placement: true, score: true },
      }),
      db.gameMatchPlayer.count({ where: { userId } }),
      db.gameMatchPlayer.count({ where: { userId, isWinner: true } }),
      db.minigameResult.count({ where: { userId } }),
      db.minigameResult.count({ where: { userId, placement: 1 } }),
      db.minigameResult.groupBy({
        by: ["minigameId"],
        where: { userId, placement: 1 },
        _count: { _all: true },
      }),
      db.minigameResult.groupBy({
        by: ["minigameId"],
        where: { userId },
        _max: { score: true },
      }),
    ]);

  const minigameWinsById: Record<string, number> = {};
  for (const group of minigameWinGroups) {
    minigameWinsById[group.minigameId] = group._count._all;
  }

  const bestScores: Record<string, number> = {};
  for (const group of minigameBestGroups) {
    if (group.minigameId === "button_mash") {
      const best = await db.minigameResult.aggregate({
        where: { userId, minigameId: "button_mash", score: { gt: 0 } },
        _min: { score: true },
      });
      bestScores[group.minigameId] = best._min.score ?? 0;
    } else {
      bestScores[group.minigameId] = group._max.score ?? 0;
    }
  }

  const secondPlace = playerRow.match.players.find((player) => player.placement === 2);

  const context: AchievementContext = {
    player: {
      placement: playerRow.placement,
      stars: playerRow.stars,
      coins: playerRow.coins,
      isWinner: playerRow.isWinner,
    },
    secondPlaceStars: secondPlace?.stars ?? null,
    maxTurns: playerRow.match.maxTurns,
    humanPlayerCount: playerRow.match.players.length,
    matchMinigames,
    totals: { matches, wins },
    minigameTotals: { played: minigamePlayed, wins: minigameWins },
    minigameWinsById,
    bestScores,
  };

  const unlockedIds = ACHIEVEMENTS.filter((achievement) => achievement.check(context)).map(
    (achievement) => achievement.id
  );

  if (unlockedIds.length === 0) return [];

  const existing = await db.userAchievement.findMany({
    where: { userId, achievementId: { in: unlockedIds } },
    select: { achievementId: true },
  });
  const existingIds = new Set(existing.map((row) => row.achievementId));
  const newIds = unlockedIds.filter((id) => !existingIds.has(id));

  if (newIds.length > 0) {
    await db.userAchievement.createMany({
      data: newIds.map((achievementId) => ({ userId, achievementId })),
      skipDuplicates: true,
    });
  }

  return newIds;
}

export function achievementCatalog() {
  return ACHIEVEMENTS.map(({ id, title, description, icon, category }) => ({
    id,
    title,
    description,
    icon,
    category,
  }));
}
