import { Router } from "express";
import { ACHIEVEMENTS, achievementCatalog } from "../game/achievements.js";
import { MINIGAMES, findMinigame } from "../game/minigames.js";
import { prisma } from "../prisma.js";
import { requireAccount, type AuthenticatedRequest } from "../middleware/auth.js";

const router = Router();

function parseLimit(value: unknown, fallback = 20): number {
  const parsed = Number(value);
  if (!Number.isInteger(parsed) || parsed < 1) return fallback;
  return Math.min(parsed, 50);
}

function roundOneDecimal(value: number): number {
  return Math.round(value * 10) / 10;
}

router.get("/users/:username/stats", requireAccount, async (req: AuthenticatedRequest, res) => {
  try {
    const username = String(req.params.username);
    const user = await prisma.user.findFirst({
      where: { username, isGuest: false },
      select: { id: true, username: true, displayName: true },
    });

    if (!user) {
      res.status(404).json({ error: "User not found" });
      return;
    }

    const [matchStats, wins, minigameGroups, minigameWinGroups, unlockedRows] = await Promise.all([
      prisma.gameMatchPlayer.aggregate({
        where: { userId: user.id },
        _count: { _all: true },
        _sum: { stars: true, coins: true },
        _avg: { placement: true },
        _min: { placement: true },
      }),
      prisma.gameMatchPlayer.count({ where: { userId: user.id, isWinner: true } }),
      prisma.minigameResult.groupBy({
        by: ["minigameId"],
        where: { userId: user.id },
        _count: { _all: true },
        _max: { score: true, createdAt: true },
        _avg: { score: true },
        _sum: { coinsEarned: true },
      }),
      prisma.minigameResult.groupBy({
        by: ["minigameId"],
        where: { userId: user.id, placement: 1 },
        _count: { _all: true },
      }),
      prisma.userAchievement.findMany({
        where: { userId: user.id },
        select: { achievementId: true, unlockedAt: true },
      }),
    ]);

    const minigameWinsById = new Map(minigameWinGroups.map((group) => [group.minigameId, group._count._all]));
    const groupsById = new Map(minigameGroups.map((group) => [group.minigameId, group]));

    const buttonMashBest = await prisma.minigameResult.aggregate({
      where: { userId: user.id, minigameId: "button_mash", score: { gt: 0 } },
      _min: { score: true },
      _avg: { score: true },
    });

    const minigames = MINIGAMES.map((definition) => {
      const group = groupsById.get(definition.id);
      if (definition.id === "button_mash") {
        return {
          ...definition,
          played: group?._count._all ?? 0,
          wins: minigameWinsById.get(definition.id) ?? 0,
          bestScore: buttonMashBest._min.score ?? null,
          averageScore:
            buttonMashBest._avg.score === null || buttonMashBest._avg.score === undefined
              ? null
              : roundOneDecimal(buttonMashBest._avg.score),
          coinsEarned: group?._sum.coinsEarned ?? 0,
          lastPlayedAt: group?._max.createdAt ?? null,
        };
      }

      return {
        ...definition,
        played: group?._count._all ?? 0,
        wins: minigameWinsById.get(definition.id) ?? 0,
        bestScore: group?._max.score ?? null,
        averageScore:
          group?._avg.score === null || group?._avg.score === undefined ? null : roundOneDecimal(group._avg.score),
        coinsEarned: group?._sum.coinsEarned ?? 0,
        lastPlayedAt: group?._max.createdAt ?? null,
      };
    });

    const minigamesPlayed = minigames.reduce((total, minigame) => total + minigame.played, 0);
    const minigameWins = minigames.reduce((total, minigame) => total + minigame.wins, 0);
    const matchesPlayed = matchStats._count._all;
    const unlockedById = new Map(unlockedRows.map((row) => [row.achievementId, row.unlockedAt]));

    const achievements = achievementCatalog().map((achievement) => ({
      ...achievement,
      unlocked: unlockedById.has(achievement.id),
      unlockedAt: unlockedById.get(achievement.id) ?? null,
    }));

    res.json({
      user,
      overall: {
        matchesPlayed,
        wins,
        winRate: matchesPlayed > 0 ? roundOneDecimal((wins / matchesPlayed) * 100) / 100 : 0,
        bestPlacement: matchStats._min.placement,
        averagePlacement:
          matchStats._avg.placement === null || matchStats._avg.placement === undefined
            ? null
            : roundOneDecimal(matchStats._avg.placement),
        totalStars: matchStats._sum.stars ?? 0,
        totalCoins: matchStats._sum.coins ?? 0,
        minigamesPlayed,
        minigameWins,
        achievementsUnlocked: unlockedRows.length,
        achievementsTotal: ACHIEVEMENTS.length,
      },
      minigames,
      achievements,
    });
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to get player stats" });
  }
});

router.get("/users/:username/history", requireAccount, async (req: AuthenticatedRequest, res) => {
  try {
    const username = String(req.params.username);
    const user = await prisma.user.findFirst({
      where: { username, isGuest: false },
      select: { id: true, username: true, displayName: true },
    });

    if (!user) {
      res.status(404).json({ error: "User not found" });
      return;
    }

    const limit = parseLimit(req.query.limit);

    const [matchRows, minigameRows] = await Promise.all([
      prisma.gameMatchPlayer.findMany({
        where: { userId: user.id },
        orderBy: { createdAt: "desc" },
        take: limit,
        include: {
          match: {
            include: {
              players: {
                orderBy: { placement: "asc" },
                select: {
                  userId: true,
                  playerName: true,
                  characterId: true,
                  placement: true,
                  stars: true,
                  coins: true,
                  isWinner: true,
                },
              },
            },
          },
        },
      }),
      prisma.minigameResult.findMany({
        where: { userId: user.id },
        orderBy: { createdAt: "desc" },
        take: limit,
      }),
    ]);

    res.json({
      user,
      matches: matchRows.map((row) => ({
        id: row.match.id,
        gameId: row.match.gameId,
        roomId: row.match.roomId,
        endedAt: row.match.endedAt,
        durationSeconds: row.match.durationSeconds,
        maxTurns: row.match.maxTurns,
        totalTurns: row.match.totalTurns,
        placement: row.placement,
        stars: row.stars,
        coins: row.coins,
        isWinner: row.isWinner,
        players: row.match.players,
      })),
      minigames: minigameRows.map((row) => ({
        id: row.id,
        gameId: row.gameId,
        minigameId: row.minigameId,
        roundNumber: row.roundNumber,
        score: row.score,
        placement: row.placement,
        coinsEarned: row.coinsEarned,
        playedAt: row.createdAt,
      })),
    });
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to get player history" });
  }
});

router.get("/leaderboards/:minigameId", requireAccount, async (req: AuthenticatedRequest, res) => {
  try {
    const minigame = findMinigame(String(req.params.minigameId));

    if (!minigame) {
      res.status(404).json({ error: "Minigame not found" });
      return;
    }

    const limit = parseLimit(req.query.limit, 25);

    let entries: Array<{
      rank: number;
      user: { id: string; username: string; displayName: string | null };
      bestScore: number;
      gamesPlayed: number;
    }> = [];
    let yourBest: number | null = null;

    if (minigame.id === "button_mash") {
      const groups = await prisma.minigameResult.groupBy({
        by: ["userId"],
        where: { minigameId: minigame.id, score: { gt: 0 } },
        _min: { score: true },
        _count: { _all: true },
        orderBy: { _min: { score: "asc" } },
        take: limit,
      });

      const users = await prisma.user.findMany({
        where: { id: { in: groups.map((group) => group.userId) }, isGuest: false },
        select: { id: true, username: true, displayName: true },
      });
      const usersById = new Map(users.map((user) => [user.id, user]));

      entries = groups
        .map((group) => {
          const user = usersById.get(group.userId);
          return user
            ? {
                user,
                bestScore: group._min.score ?? 0,
                gamesPlayed: group._count._all,
              }
            : null;
        })
        .filter((entry): entry is NonNullable<typeof entry> => entry !== null)
        .map((entry, index) => ({ rank: index + 1, ...entry }));

      if (req.userId) {
        const best = await prisma.minigameResult.aggregate({
          where: { userId: req.userId, minigameId: minigame.id, score: { gt: 0 } },
          _min: { score: true },
        });
        yourBest = best._min.score;
      }
    } else {
      const groups = await prisma.minigameResult.groupBy({
        by: ["userId"],
        where: { minigameId: minigame.id },
        _max: { score: true },
        _count: { _all: true },
        orderBy: { _max: { score: "desc" } },
        take: limit,
      });

      const users = await prisma.user.findMany({
        where: { id: { in: groups.map((group) => group.userId) }, isGuest: false },
        select: { id: true, username: true, displayName: true },
      });
      const usersById = new Map(users.map((user) => [user.id, user]));

      entries = groups
        .map((group) => {
          const user = usersById.get(group.userId);
          return user
            ? {
                user,
                bestScore: group._max.score ?? 0,
                gamesPlayed: group._count._all,
              }
            : null;
        })
        .filter((entry): entry is NonNullable<typeof entry> => entry !== null)
        .map((entry, index) => ({ rank: index + 1, ...entry }));

      if (req.userId) {
        const best = await prisma.minigameResult.aggregate({
          where: { userId: req.userId, minigameId: minigame.id },
          _max: { score: true },
        });
        yourBest = best._max.score;
      }
    }

    res.json({ minigame, entries, yourBest });
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to get leaderboard" });
  }
});

export default router;
