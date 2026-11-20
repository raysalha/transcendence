import { Router } from "express";
import bcrypt from "bcrypt";
import { verify } from "otplib";
import { prisma } from "../../prisma.js";
import { formatZodError, loginSchema } from "../../schemas/auth.js";
import { createSession, sessionLabel } from "../../utils/session.js";
import { toPublicUser } from "../../utils/user.js";

const router = Router();

router.post("/login", async (req, res) => {
  try {
    const result = loginSchema.safeParse(req.body);

    if (!result.success) {
      res.status(400).json({
        error: formatZodError(result.error),
        details: result.error.issues,
      });
      return;
    }

    const { email, password } = result.data;

    const user = await prisma.user.findFirst({
      where: { email: { equals: email, mode: "insensitive" } },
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

      res.json({ requiresTwoFactor: true, challengeId: challenge.id });

      return;
    }

    const { accessToken, sessionId } = await createSession(
      res,
      user.id,
      sessionLabel(req.body.sessionLabel),
      user.isGuest,
    );

    res.json({ accessToken, user: toPublicUser(user), sessionId });
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Internal server error" });
  }
});

router.post("/login/2fa", async (req, res) => {
  try {
    const { challengeId, token } = req.body;

    const challenge = await prisma.loginChallenge.findUnique({
      where: { id: challengeId },
      include: { user: true },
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

    const { accessToken, sessionId } = await createSession(
      res,
      user.id,
      sessionLabel(req.body.sessionLabel, null),
      user.isGuest,
    );

    res.json({ accessToken, user: toPublicUser(user), sessionId });
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Internal server error" });
  }
});

export default router;
