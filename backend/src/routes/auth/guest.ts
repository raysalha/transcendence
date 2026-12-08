import { randomBytes } from "node:crypto";
import { Router } from "express";
import { refreshCookieOptions } from "../../config/cookies.js";
import { prisma } from "../../prisma.js";
import { createAccessToken, getRefreshExpiration } from "../../utils/jwt.js";
import { generateRefreshToken, hashRefreshToken } from "../../utils/refresh.js";

const router = Router();

function guestIdentity() {
  const suffix = randomBytes(6).toString("hex");

  return {
    email: `guest_${suffix}@guests.local`,
    username: `guest_${suffix}`,
    displayName: `Guest ${suffix.slice(0, 4).toUpperCase()}`,
  };
}

router.post("/guest", async (_req, res) => {
  try {
    const identity = guestIdentity();
    const user = await prisma.user.create({
      data: {
        ...identity,
        isGuest: true,
      },
      select: {
        id: true,
        email: true,
        username: true,
        displayName: true,
        avatarUrl: true,
      },
    });

    const refreshToken = generateRefreshToken();
    const tokenHash = hashRefreshToken(refreshToken);
    const expiresAt = getRefreshExpiration();

    const session = await prisma.refreshToken.create({
      data: {
        userId: user.id,
        tokenHash,
        expiresAt,
        label: "Guest session",
      },
      select: {
        id: true,
      },
    });

    res.cookie("refreshToken", refreshToken, {
      ...refreshCookieOptions,
      expires: expiresAt,
    });

    res.status(201).json({
      accessToken: createAccessToken(user.id, session.id, true),
      user: {
        id: user.id,
        email: user.email,
        username: user.username,
        displayName: user.displayName,
        avatarUrl: user.avatarUrl,
        hasPassword: false,
        hasGoogle: false,
        isGuest: true,
      },
      sessionId: session.id,
    });
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Could not start a guest session" });
  }
});

export default router;
