import { Router } from "express";
import { refreshCookieOptions } from "../../config/cookies.js";
import { prisma } from "../../prisma.js";
import { createAccessToken } from "../../utils/jwt.js";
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
      await prisma.refreshToken.delete({
        where: { id: refreshToken.id },
      });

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

    const accessToken = createAccessToken(refreshToken.userId, user.isGuest);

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
  const token = req.cookies.refreshToken;

  if (token) {
    const hash = hashRefreshToken(token);

    await prisma.refreshToken.deleteMany({
      where: { tokenHash: hash },
    });
  }

  res.clearCookie("refreshToken", refreshCookieOptions);

  res.sendStatus(204);
});

export default router;
