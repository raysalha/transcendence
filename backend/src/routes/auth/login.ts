import { Router } from "express";
import { refreshCookieOptions } from "../../config/cookies.js";
import { prisma } from "../../prisma.js";
import { loginSchema } from "../../schemas/auth.js";
import { createAccessToken, getRefreshExpiration } from "../../utils/jwt.js";
import { generateRefreshToken, hashRefreshToken } from "../../utils/refresh.js";
import bcrypt from "bcrypt";
import { verify } from "otplib";

const router = Router();

router.post("/login", async (req, res) => {
  try {
    const result = loginSchema.safeParse(req.body);

    if (!result.success) {
      res.status(400).json({
        error: "Invalid input",
        details: result.error.issues,
      });
      return;
    }

    const { email, password } = result.data;

    const user = await prisma.user.findUnique({
      where: {
        email,
      },
    });

    if (!user || !user.passwordHash) {
      res.status(401).json({ error: "Invalid email or password" });
      return;
    }

    const passwordMatches = await bcrypt.compare(password, user.passwordHash);

    if (!passwordMatches) {
      res.status(401).json({ error: "Invalid email or password" });
      return;
    }

    if (user.twoFactorEnabled) {
      const challenge = await prisma.loginChallenge.create({
        data: {
          userId: user.id,
          expiresAt: new Date(Date.now() + 5 * 60 * 1000),
        },
      });

      res.json({
        requiresTwoFactor: true,
        challengeId: challenge.id,
      });

      return;
    }

    const accessToken = createAccessToken(user.id);
    const refreshToken = generateRefreshToken();
    const refreshHash = hashRefreshToken(refreshToken);
    const expiresAt = getRefreshExpiration();

    const label =
      typeof req.body.sessionLabel === "string" ? req.body.sessionLabel.trim().slice(0, 100) : "Web Session";

    const token_data = await prisma.refreshToken.create({
      data: {
        userId: user.id,
        tokenHash: refreshHash,
        expiresAt,
        label,
      },
      select: {
        id: true,
      },
    });

    res.cookie("refreshToken", refreshToken, {
      ...refreshCookieOptions,
      expires: expiresAt,
    });

    res.json({
      accessToken,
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
      sessionId: token_data.id,
    });
  } catch (error) {
    console.error(error);

    res.status(500).json({ error: "Internal server error" });
  }
});

router.post("/login/2fa", async (req, res) => {
  try {
    const { challengeId, token } = req.body;

    const challenge = await prisma.loginChallenge.findUnique({
      where: {
        id: challengeId,
      },
      include: {
        user: true,
      },
    });

    if (!challenge) {
      res.status(401).json({ error: "Invalid challenge" });
      return;
    }

    if (challenge.expiresAt < new Date()) {
      await prisma.loginChallenge.delete({
        where: { id: challenge.id },
      });

      res.status(401).json({ error: "Challenge expired" });
      return;
    }

    if (!challenge.user || !token) {
      res.status(400).json({ error: "User and 2FA code are required" });
      return;
    }

    const user = await prisma.user.findUnique({
      where: { id: challenge.user.id },
    });

    if (!user) {
      res.status(401).json({ error: "Invalid login" });
      return;
    }

    if (!user.twoFactorEnabled || !user.twoFactorSecret) {
      res.status(400).json({ error: "2FA is not enabled" });
      return;
    }

    const result = await verify({
      token,
      secret: user.twoFactorSecret,
      epochTolerance: [5, 0],
    });

    if (!result.valid) {
      res.status(401).json({ error: "Invalid code" });
      return;
    }

    const accessToken = createAccessToken(user.id);
    const refreshToken = generateRefreshToken();
    const refreshHash = hashRefreshToken(refreshToken);
    const expiresAt = getRefreshExpiration();

    const label = typeof req.body.sessionLabel === "string" ? req.body.sessionLabel.trim().slice(0, 100) : null;

    const token_data = await prisma.refreshToken.create({
      data: {
        userId: user.id,
        tokenHash: refreshHash,
        expiresAt,
        label,
      },
      select: {
        id: true,
      },
    });

    res.cookie("refreshToken", refreshToken, {
      ...refreshCookieOptions,
      expires: expiresAt,
    });

    res.json({
      accessToken,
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
      sessionId: token_data.id,
    });
  } catch (error) {
    console.error(error);

    res.status(500).json({ error: "Internal server error" });
  }
});

export default router;
