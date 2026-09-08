import { Router } from "express";
import { prisma } from "../../prisma.js";
import { AuthenticatedRequest, requireAuth } from "../../middleware/auth.js";
import { verify, generateSecret, generateURI } from "otplib";
import QRCode from "qrcode";

const router = Router();

router.post("/2fa/isenabled",
  requireAuth,
  async (req: AuthenticatedRequest, res) => {
    const user = await prisma.user.findUnique({
      where: {
        id: req.userId,
      },
      select: {
        twoFactorEnabled: true,
      },
    });

    if (!user) {
      res.sendStatus(404);
      return;
    }


    res.json({
      isEnabled: user.twoFactorEnabled,
    });

  }
)

router.post("/2fa/disable",
  requireAuth,
  async (req: AuthenticatedRequest, res) => {
    const user = await prisma.user.findUnique({
      where: {
        id: req.userId,
      },
      select: {
        twoFactorEnabled: true,
      },
    });

    if (!user) {
      res.sendStatus(404);
      return;
    }

    if (!user.twoFactorEnabled) {
      res.status(400).json({
        error: "2FA is already disbled",
      });
      return;
    }

    await prisma.user.update({
      where: {
        id: req.userId,
      },
      data: {
        twoFactorEnabled: false,
        twoFactorSecret: null,
      },
    });

    res.json({
      success: true,
    });

  }
)

router.post(
  "/2fa/setup",
  requireAuth,
  async (req: AuthenticatedRequest, res) => {
    const user = await prisma.user.findUnique({
      where: {
        id: req.userId,
      },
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
      issuer: "Todo App",
      label: user.email,
      secret,
    });

    const qrCode = await QRCode.toDataURL(otpAuthUrl);

    res.json({
      secret,
      qrCode,
    });
  },
);

router.post(
  "/2fa/verify",
  requireAuth,
  async (req: AuthenticatedRequest, res) => {
    const { token, secret } = req.body;

    const result = await verify({
      token,
      secret,
    });

    if (!result.valid) {
      res.status(400).json({
        error: "Invalid 2FA code",
      });
      return;
    }

    await prisma.user.update({
      where: {
        id: req.userId,
      },
      data: {
        twoFactorEnabled: true,
        twoFactorSecret: secret,
      },
    });

    res.json({
      success: true,
    });
  },
);

export default router;
