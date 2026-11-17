import { Router } from "express";
import { timingSafeEqual } from "node:crypto";
import { z } from "zod";
import { evaluateAchievements } from "../game/achievements.js";
import { isMinigameId } from "../game/minigames.js";
import { prisma } from "../prisma.js";

const router = Router();

const GAME_RESULTS_SECRET = process.env.GAME_RESULTS_SECRET ?? "";

const playerSchema = z.object({
  userId: z.string().max(128).optional().default(""),
  playerNumber: z.number().int().min(1).max(8),
  playerName: z.string().trim().max(64),
  characterId: z.number().int().min(0).max(16).default(1),
  stars: z.number().int().min(0).max(99_999),
  coins: z.number().int().min(0).max(999_999),
  isBot: z.boolean().default(false),
});

const minigameResultSchema = z.object({
  minigameId: z.string().max(64),
  roundNumber: z.number().int().min(0).max(9_999),
  playerNumber: z.number().int().min(1).max(8),
  userId: z.string().max(128).optional().default(""),
  playerName: z.string().trim().max(64),
  score: z.number().int().min(0).max(1_000_000),
  placement: z.number().int().min(1).max(8),
  coinsEarned: z.number().int().min(0).max(99_999),
});

const gameResultSchema = z.object({
  gameId: z.string().trim().min(1).max(128),
  roomId: z.string().trim().max(32).default(""),
  maxTurns: z.number().int().min(1).max(999),
  totalTurns: z.number().int().min(1).max(9_999),
  durationSeconds: z.number().int().min(0).max(86_400).default(0),
  startedAtUnix: z.number().finite().optional(),
  endedAtUnix: z.number().finite().optional(),
  players: z.array(playerSchema).min(1).max(8),
  minigameResults: z.array(minigameResultSchema).max(500).default([]),
});

// Compare the provided secret with GAME_RESULTS_SECRET.
function secretMatches(provided: unknown): boolean {
  if (!GAME_RESULTS_SECRET || typeof provided !== "string") return false;

  const given = Buffer.from(provided);
  const expected = Buffer.from(GAME_RESULTS_SECRET);

  if (given.length !== expected.length) return false;
  return timingSafeEqual(given, expected);
}

// Convert Unix seconds to a Date, falling back when missing.
function toDate(unixSeconds: number | undefined, fallback: Date): Date {
  if (unixSeconds === undefined || !Number.isFinite(unixSeconds)) return fallback;
  const date = new Date(Math.round(unixSeconds * 1000));
  return Number.isNaN(date.getTime()) ? fallback : date;
}

// Accept a finished match from the Godot server.
router.post("/internal/game-results", async (req, res) => {
  if (!GAME_RESULTS_SECRET) {
    console.error("GAME_RESULTS_SECRET is not configured; rejecting game result");
    res.status(503).json({ error: "Game result ingestion is not configured" });
    return;
  }

  if (!secretMatches(req.headers["x-game-server-secret"])) {
    res.status(401).json({ error: "Unauthorized" });
    return;
  }

  const parsed = gameResultSchema.safeParse(req.body);

  if (!parsed.success) {
    res.status(400).json({ error: "Invalid game result", details: parsed.error.issues });
    return;
  }

  const data = parsed.data;
  const now = new Date();
  const endedAt = toDate(data.endedAtUnix, now);
  const startedAt = toDate(data.startedAtUnix, endedAt);

  const humanPlayers = data.players.filter(
    (player) => !player.isBot && player.userId.length > 0 && !player.userId.startsWith("BOT_")
  );

  if (humanPlayers.length === 0) {
    res.json({ recorded: false, reason: "No registered players" });
    return;
  }

  const existing = await prisma.gameMatch.findUnique({
    where: { gameId: data.gameId },
    select: { id: true },
  });

  if (existing) {
    res.json({ recorded: false, reason: "Already recorded", matchId: existing.id });
    return;
  }

  const registeredUsers = await prisma.user.findMany({
    where: {
      id: { in: humanPlayers.map((player) => player.userId) },
      isGuest: false,
    },
    select: { id: true },
  });
  const registeredIds = new Set(registeredUsers.map((user) => user.id));
  const validPlayers = humanPlayers.filter((player) => registeredIds.has(player.userId));

  if (validPlayers.length === 0) {
    res.json({ recorded: false, reason: "No registered players" });
    return;
  }

  // Placement is decided by stars, then coins, then seat order. This matches
  // the board game's winner selection.
  const rankedPlayers = [...data.players].sort((a, b) => {
    if (a.stars !== b.stars) return b.stars - a.stars;
    if (a.coins !== b.coins) return b.coins - a.coins;
    return a.playerNumber - b.playerNumber;
  });
  const placementByuserId = new Map<string, { placement: number; isWinner: boolean }>();

  rankedPlayers.forEach((player, index) => {
    if (!validPlayers.some((valid) => valid.userId === player.userId)) return;
    placementByuserId.set(player.userId, {
      placement: index + 1,
      isWinner: index === 0,
    });
  });

  const validUserIds = new Set(validPlayers.map((player) => player.userId));
  const minigameResults = data.minigameResults.filter(
    (result) => validUserIds.has(result.userId) && isMinigameId(result.minigameId)
  );

  try {
    const match = await prisma.gameMatch.create({
      data: {
        gameId: data.gameId,
        roomId: data.roomId,
        maxTurns: data.maxTurns,
        totalTurns: data.totalTurns,
        durationSeconds: data.durationSeconds,
        startedAt,
        endedAt,
        players: {
          create: validPlayers.map((player) => {
            const placement = placementByuserId.get(player.userId);
            return {
              userId: player.userId,
              playerNumber: player.playerNumber,
              playerName: player.playerName || "Player",
              characterId: player.characterId,
              placement: placement?.placement ?? data.players.length,
              stars: player.stars,
              coins: player.coins,
              isWinner: placement?.isWinner ?? false,
            };
          }),
        },
        minigameResults: {
          create: minigameResults.map((result) => ({
            gameId: data.gameId,
            minigameId: result.minigameId,
            roundNumber: result.roundNumber,
            userId: result.userId,
            playerNumber: result.playerNumber,
            playerName: result.playerName || "Player",
            score: result.score,
            placement: result.placement,
            coinsEarned: result.coinsEarned,
          })),
        },
      },
      select: { id: true },
    });

    const unlocked: Record<string, string[]> = {};

    for (const player of validPlayers) {
      try {
        unlocked[player.userId] = await evaluateAchievements(prisma, player.userId, match.id);
      } catch (error) {
        console.error(`Failed to evaluate achievements for ${player.userId}:`, error);
      }
    }

    res.status(201).json({
      recorded: true,
      matchId: match.id,
      players: validPlayers.length,
      minigameResults: minigameResults.length,
      unlocked,
    });
  } catch (error) {
    // A duplicate gameId is harmless: the Godot server retried or two
    // observers raced. Everything else is a real ingestion failure.
    if (typeof error === "object" && error !== null && "code" in error && error.code === "P2002") {
      const duplicate = await prisma.gameMatch.findUnique({
        where: { gameId: data.gameId },
        select: { id: true },
      });
      res.json({ recorded: false, reason: "Already recorded", matchId: duplicate?.id });
      return;
    }

    console.error("Failed to record game result:", error);
    res.status(500).json({ error: "Failed to record game result" });
  }
});

export default router;
