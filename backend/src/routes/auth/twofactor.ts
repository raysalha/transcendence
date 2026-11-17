import { Router } from "express";
import bcrypt from "bcrypt";
import { prisma } from "../../prisma.js";
import { AuthenticatedRequest, requireAccount } from "../../middleware/auth.js";
import { verify, generateSecret, generateURI } from "otplib";
import QRCode from "qrcode";

const APP_NAME = "42 Party";

const router = Router();

router.post("/2fa/isenabled", requireAccount, async (req: AuthenticatedRequest, res) => {
  const user = await prisma.user.findUnique({
    where: { id: req.userId },
    select: {
      twoFactorEnabled: true,
    },
  });

  if (!user) {
    res.sendStatus(404);
    return;
  }

  res.json({ isEnabled: user.twoFactorEnabled });
});

router.post("/2fa/disable", requireAccount, async (req: AuthenticatedRequest, res) => {
  const user = await prisma.user.findUnique({
    where: { id: req.userId },
    select: {
      twoFactorEnabled: true,
      passwordHash: true,
    },
  });

  if (!user) {
    res.sendStatus(404);
    return;
  }

  if (!user.twoFactorEnabled) {
    res.status(400).json({
      error: "2FA is already disabled",
    });
    return;
  }

  // Accounts with a password must confirm it before 2FA can be removed.
  // Google-only accounts have no password to verify.
  if (user.passwordHash) {
    const password = typeof req.body?.password === "string" ? req.body.password : "";

    if (!password) {
      res.status(400).json({ error: "Password is required to disable 2FA" });
      return;
    }

    const passwordMatches = await bcrypt.compare(password, user.passwordHash);

    if (!passwordMatches) {
      res.status(401).json({ error: "Incorrect password" });
      return;
    }
  }

  await prisma.user.update({
    where: { id: req.userId },
    data: {
      twoFactorEnabled: false,
      twoFactorSecret: null,
    },
  });

  res.json({ success: true });
});

router.post("/2fa/setup", requireAccount, async (req: AuthenticatedRequest, res) => {
  const user = await prisma.user.findUnique({
    where: { id: req.userId },
    select: {
      email: true,
      twoFactorEnabled: true,
    },
  });

  if (!user) {
    res.sendStatus(404);
    return;
  }

  if (user.twoFactorEnabled) {
    res.status(400).json({
      error: "2FA is already enabled",
    });
    return;
  }

  const secret = generateSecret();

  const otpAuthUrl = generateURI({
    issuer: APP_NAME,
    label: user.email,
    secret,
  });

  const qrCode = await QRCode.toDataURL(otpAuthUrl);

  res.json({ secret, qrCode });
});

router.post("/2fa/verify", requireAccount, async (req: AuthenticatedRequest, res) => {
  const { token, secret } = req.body;

  const result = await verify({
    token,
    secret,
    epochTolerance: [5, 0],
  });

  if (!result.valid) {
    res.status(400).json({
      error: "Invalid 2FA code",
    });
    return;
  }

  await prisma.user.update({
    where: { id: req.userId },
    data: {
      twoFactorEnabled: true,
      twoFactorSecret: secret,
    },
  });

  res.json({ success: true });
});

export default router;
