import { Router } from "express";
import { refreshCookieOptions } from "../../config/cookies.js";
import { prisma } from "../../prisma.js";
import { createAccessToken, verifyAccessToken } from "../../utils/jwt.js";
import { emitToUser } from "../../realtime.js";
import { forceDisconnectSession, forceDisconnectUser } from "../../utils/cleanup.js";
import { deleteGuestUser } from "../../utils/guests.js";
import { hashRefreshToken } from "../../utils/refresh.js";
import { publicUserSelect, toPublicUser } from "../../utils/user.js";

const router = Router();

router.post("/refresh", async (req, res) => {
  try {
    const token = req.cookies.refreshToken;

    if (!token) {
      res.status(401).json({ error: "Missing refresh token" });
      return;
    }

    const hash = hashRefreshToken(token);

    const refreshToken = await prisma.refreshToken.findUnique({
      where: { tokenHash: hash },
    });

    if (!refreshToken) {
      res.status(401).json({ error: "Invalid refresh token" });
      return;
    }

    if (refreshToken.expiresAt < new Date()) {
      try {
        const deletedGuest = await deleteGuestUser(refreshToken.userId);
        if (!deletedGuest) {
          await prisma.refreshToken.deleteMany({
            where: { id: refreshToken.id },
          });
        }
      } catch (error) {
        console.error(error);
      }

      res.status(401).json({ error: "Refresh token expired" });
      return;
    }

    const user = await prisma.user.findUnique({
      where: { id: refreshToken.userId },
      select: publicUserSelect,
    });

    if (!user) {
      res.status(401).json({ error: "User not found" });
      return;
    }

    const accessToken = createAccessToken(refreshToken.userId, refreshToken.id, user.isGuest);

    res.json({
      accessToken,
      user: toPublicUser(user),
      sessionId: refreshToken.id,
    });
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Internal server error" });
  }
});

router.post("/logout", async (req, res) => {
  const sessionIds = new Set<string>();
  let bearerUserId: string | null = null;
  let bearerIsGuest = false;
  let cookieUserId: string | null = null;

  // Prefer the access token's session id so logout also works after the
  // refresh cookie or its database row has already been removed.
  const authorization = req.headers.authorization;
  if (authorization?.startsWith("Bearer ")) {
    const identity = verifyAccessToken(authorization.slice("Bearer ".length));

    if (identity) {
      bearerUserId = identity.userId;
      bearerIsGuest = identity.isGuest;
      sessionIds.add(identity.sessionId);
    }
  }

  const token = req.cookies.refreshToken;

  if (token) {
    const hash = hashRefreshToken(token);

    try {
      const session = await prisma.refreshToken.findUnique({
        where: { tokenHash: hash },
        select: { id: true, userId: true },
      });

      if (session) {
        cookieUserId = session.userId;
        sessionIds.add(session.id);
      }
    } catch (error) {
      console.error(error);
    }
  }

  try {
    let deletedGuestUserId: string | null = null;

    if (cookieUserId && (await deleteGuestUser(cookieUserId))) {
      deletedGuestUserId = cookieUserId;
    } else if (bearerIsGuest && bearerUserId && (await deleteGuestUser(bearerUserId))) {
      deletedGuestUserId = bearerUserId;
    }

    // Deleting a guest cascades all of their refresh sessions.
    if (!deletedGuestUserId && sessionIds.size > 0) {
      await prisma.refreshToken.deleteMany({
        where: { id: { in: [...sessionIds] } },
      });
    }

    const accountUserId = bearerUserId ?? cookieUserId;

    if (accountUserId && !deletedGuestUserId) {
      emitToUser(accountUserId, "sessions:changed", { userId: accountUserId });
    }

    for (const sessionId of sessionIds) {
      forceDisconnectSession(sessionId);
    }

    if (deletedGuestUserId) {
      forceDisconnectUser(deletedGuestUserId);
    }
  } catch (error) {
    console.error(error);
  }

  res.clearCookie("refreshToken", refreshCookieOptions);

  res.sendStatus(204);
});

export default router;
