import { Router } from "express";
import bcrypt from "bcrypt";
import { refreshCookieOptions } from "../../config/cookies.js";
import { prisma } from "../../prisma.js";
import { formatZodError, registerSchema } from "../../schemas/auth.js";
import { createAccessToken, getRefreshExpiration } from "../../utils/jwt.js";
import { generateRefreshToken, hashRefreshToken } from "../../utils/refresh.js";

const router = Router();

router.post("/register", async (req, res) => {
  try {
    const result = registerSchema.safeParse(req.body);

    if (!result.success) {
      res.status(400).json({
        error: formatZodError(result.error),
        details: result.error.issues,
      });
      return;
    }

    const { displayName, username, email, password } = result.data;
    const normalizedUsername = username.trim().toLowerCase();

    const existingUser = await prisma.user.findUnique({ where: { username: normalizedUsername } });
    const existingEmail = await prisma.user.findUnique({ where: { email } });

    if (existingUser) {
      res.status(409).json({ error: "Username already registered" });
      return;
    }

    if (existingEmail) {
      res.status(409).json({ error: "Email already registered" });
      return;
    }

    const passwordHash = await bcrypt.hash(password, 12);

    const user = await prisma.user.create({
      data: {
        displayName,
        username: normalizedUsername,
        email,
        passwordHash,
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

    const accessToken = createAccessToken(user.id);
    const refreshToken = generateRefreshToken();
    const refreshHash = hashRefreshToken(refreshToken);
    const expiresAt = getRefreshExpiration();

    const label =
      typeof req.body.sessionLabel === "string" ? req.body.sessionLabel.trim().slice(0, 100) : "Web Session";

    const session = await prisma.refreshToken.create({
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

    res.status(201).json({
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
      sessionId: session.id,
    });
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Internal server error" });
  }
});

export default router;
