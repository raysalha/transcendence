import { Router } from "express";

import { prisma } from "../prisma.js";
import { emitToUser } from "../realtime.js";
import { requireAccount, type AuthenticatedRequest } from "../middleware/auth.js";
import { formatZodError, surveySchema } from "../schemas/auth.js";
import { getInGameUserCount } from "../game/game-proxy.js";
import { getOnlineUserCount } from "../presence.js";

const router = Router();

router.post("/survey", requireAccount, async (req: AuthenticatedRequest, res) => {
  try {
    const userId = req.userId;
    if (!userId) {
      res.status(401).json({ error: "Unauthorized" });
      return;
    }

    const result = surveySchema.safeParse(req.body);
    if (!result.success) {
      res.status(400).json({
        error: formatZodError(result.error),
        details: result.error.issues,
      });
      return;
    }

    const { marioPartyFamiliarity, is42Student } = result.data;
    const intraUsername = is42Student ? (result.data.intraUsername ?? "").trim() : null;

    const user = await prisma.user.update({
      where: { id: userId },
      data: {
        marioPartyFamiliarity,
        is42Student,
        intraUsername,
        surveyCompleted: true,
      },
      select: {
        id: true,
        email: true,
        username: true,
        displayName: true,
        avatarUrl: true,
        passwordHash: true,
        googleId: true,
        isAdmin: true,
        surveyCompleted: true,
      },
    });

    // Keep the user's other tabs in sync.
    emitToUser(userId, "account:updated", { surveyCompleted: true });

    res.json({
      user: {
        id: user.id,
        email: user.email,
        username: user.username,
        displayName: user.displayName,
        avatarUrl: user.avatarUrl,
        hasPassword: user.passwordHash !== null,
        hasGoogle: user.googleId !== null,
        isAdmin: user.isAdmin,
        surveyCompleted: user.surveyCompleted,
      },
    });
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to save survey" });
  }
});

router.get("/admin/survey/results", requireAccount, async (req: AuthenticatedRequest, res) => {
  try {
    const userId = req.userId;
    if (!userId) {
      res.status(401).json({ error: "Unauthorized" });
      return;
    }

    const adminUser = await prisma.user.findUnique({
      where: { id: userId },
      select: { isAdmin: true },
    });

    if (!adminUser?.isAdmin) {
      res.status(403).json({ error: "Forbidden" });
      return;
    }

    const now = new Date();
    const dayAgo = new Date(now.getTime() - 24 * 60 * 60 * 1000);
    const weekAgo = new Date(now.getTime() - 7 * 24 * 60 * 60 * 1000);

    const [
      users,
      matchesTotal,
      minigameResultsTotal,
      activeSessions,
      friendshipsAccepted,
      friendRequestsPending,
      messagesTotal,
      usersLast24h,
      usersLast7d,
    ] = await Promise.all([
      prisma.user.findMany({
        where: { isGuest: false },
        select: {
          id: true,
          username: true,
          displayName: true,
          surveyCompleted: true,
          marioPartyFamiliarity: true,
          is42Student: true,
          intraUsername: true,
          createdAt: true,
        },
        orderBy: { createdAt: "asc" },
      }),
      prisma.gameMatch.count({
        where: { players: { some: { user: { isGuest: false } } } },
      }),
      prisma.minigameResult.count({
        where: { user: { isGuest: false } },
      }),
      prisma.refreshToken.count({
        where: { expiresAt: { gt: now }, user: { isGuest: false } },
      }),
      prisma.friendRequest.count({
        where: {
          status: "ACCEPTED",
          sender: { isGuest: false },
          receiver: { isGuest: false },
        },
      }),
      prisma.friendRequest.count({
        where: {
          status: "PENDING",
          sender: { isGuest: false },
          receiver: { isGuest: false },
        },
      }),
      prisma.message.count({
        where: { sender: { isGuest: false }, receiver: { isGuest: false } },
      }),
      prisma.user.count({
        where: { isGuest: false, createdAt: { gte: dayAgo } },
      }),
      prisma.user.count({
        where: { isGuest: false, createdAt: { gte: weekAgo } },
      }),
    ]);

    const marioParty = {
      played: 0,
      heard_not_played: 0,
      never: 0,
      unanswered: 0,
    };

    const fortyTwo = {
      yes: 0,
      no: 0,
      unanswered: 0,
    };

    for (const user of users) {
      if (user.marioPartyFamiliarity === "played") marioParty.played++;
      else if (user.marioPartyFamiliarity === "heard_not_played") marioParty.heard_not_played++;
      else if (user.marioPartyFamiliarity === "never") marioParty.never++;
      else marioParty.unanswered++;

      if (user.is42Student === true) fortyTwo.yes++;
      else if (user.is42Student === false) fortyTwo.no++;
      else fortyTwo.unanswered++;
    }

    res.json({
      totals: {
        users: users.length,
        completed: users.filter((u) => u.surveyCompleted).length,
      },
      dashboard: {
        onlineUsers: getOnlineUserCount(),
        inGameUsers: getInGameUserCount(),
        matchesTotal,
        minigameResultsTotal,
        activeSessions,
        friendshipsAccepted,
        friendRequestsPending,
        messagesTotal,
        usersLast24h,
        usersLast7d,
      },
      charts: {
        marioParty,
        fortyTwo,
      },
      users,
    });
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to load survey results" });
  }
});

export default router;
