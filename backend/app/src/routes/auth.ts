import { Router } from "express";
import bcrypt from "bcrypt";
import { prisma } from "../prisma.js";
import { registerSchema, loginSchema, changePasswordSchema } from "../schemas/auth.js";
import { createAccessToken, getRefreshExpiration } from "../utils/jwt.js";
import { generateRefreshToken, hashRefreshToken } from "../utils/refresh.js";
import { AuthenticatedRequest, requireAuth } from "../middleware/auth.js";
import { googleOAuth2Client } from "../auth/google.js";
import { google } from "googleapis";
import { verify, generateSecret, generateURI } from "otplib";
import QRCode from "qrcode";

const router = Router();

router.post("/register", async (req, res) => {
  try {
    const result = registerSchema.safeParse(req.body);

    if (!result.success) {
      res.status(400).json({
        error: "Invalid input",
        details: result.error.issues,
      });
      return;
    }

    const { email, password } = result.data;

    const existingUser = await prisma.user.findUnique({
      where: {
        email,
      },
    });

    if (existingUser) {
      res.status(409).json({
        error: "Email already registered",
      });
      return;
    }

    const passwordHash = await bcrypt.hash(password, 12);

    const user = await prisma.user.create({
      data: {
        email,
        passwordHash,
      },
      select: {
        id: true,
        email: true,
        createdAt: true,
      },
    });

    res.status(201).json({
      user,
    });
  } catch (error) {
    console.error(error);

    res.status(500).json({
      error: "Internal server error",
    });
  }
});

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
      res.status(401).json({
        error: "Invalid email or password",
      });
      return;
    }

    const passwordMatches = await bcrypt.compare(password, user.passwordHash);

    if (!passwordMatches) {
      res.status(401).json({
        error: "Invalid email or password",
      });
      return;
    }

    if (user.twoFactorEnabled) {
      const challenge = await prisma.loginChallenge.create({
        data: {
          userId: user.id,
          expiresAt: new Date(
            Date.now() + 5 * 60 * 1000,
          ),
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

    const label = typeof req.body.sessionLabel === "string"
        ? req.body.sessionLabel.trim().slice(0, 100)
        : "Web Session";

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
      httpOnly: true,
      secure: false,
      sameSite: "lax",
      expires: expiresAt,
    });

    res.json({
      accessToken,
      user: {
        id: user.id,
        email: user.email,
      },
      sessionId: token_data.id,
    });
  } catch (error) {
    console.error(error);

    res.status(500).json({
      error: "Internal server error",
    });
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
      res.status(401).json({
        error: "Invalid challenge",
      });
      return;
    }

    if (challenge.expiresAt < new Date()) {
      await prisma.loginChallenge.delete({
        where: {
          id: challenge.id,
        },
      });

      res.status(401).json({
        error: "Challenge expired",
      });
      return;
    }

    if (!challenge.user || !token) {
      res.status(400).json({
        error: "User and 2FA code are required",
      });
      return;
    }

    const user = await prisma.user.findUnique({
      where: {
        id: challenge.user.id,
      },
    });

    if (!user) {
      res.status(401).json({
        error: "Invalid login",
      });
      return;
    }

    if (!user.twoFactorEnabled || !user.twoFactorSecret) {
      res.status(400).json({
        error: "2FA is not enabled",
      });
      return;
    }

    const result = await verify({
      token,
      secret: user.twoFactorSecret,
    });

    if (!result.valid) {
      res.status(401).json({
        error: "Invalid code",
      });
      return;
    }

    const accessToken = createAccessToken(user.id);
    const refreshToken = generateRefreshToken();
    const refreshHash = hashRefreshToken(refreshToken);
    const expiresAt = getRefreshExpiration();

    const label = typeof req.body.sessionLabel === "string"
        ? req.body.sessionLabel.trim().slice(0, 100)
        : null;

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
      httpOnly: true,
      secure: false,
      sameSite: "lax",
      expires: expiresAt,
    });

    res.json({
      accessToken,
      user: {
        id: user.id,
        email: user.email,
        hasPassword: user.passwordHash !== null,
        hasGoogle: user.googleId !== null,
      },
      sessionId: token_data.id,
    });
  } catch (error) {
    console.error(error);

    res.status(500).json({
      error: "Internal server error",
    });
  }
});

router.post("/refresh", async (req, res) => {
  try {
    const token = req.cookies.refreshToken;

    if (!token) {
      res.status(401).json({
        error: "Missing refresh token",
      });
      return;
    }

    const hash = hashRefreshToken(token);

    const refreshToken = await prisma.refreshToken.findUnique({
      where: {
        tokenHash: hash,
      },
    });

    if (!refreshToken) {
      res.status(401).json({
        error: "Invalid refresh token",
      });
      return;
    }

    if (refreshToken.expiresAt < new Date()) {
      await prisma.refreshToken.delete({
        where: {
          id: refreshToken.id,
        },
      });

      res.status(401).json({
        error: "Refresh token expired",
      });
      return;
    }

    const user = await prisma.user.findUnique({
      where: {
        id: refreshToken.userId,
      },
      select: {
        id: true,
        email: true,
        passwordHash: true,
        googleId: true,
      },
    });

    if (!user) {
      res.status(401).json({
        error: "User not found",
      });
      return;
    }

    const accessToken = createAccessToken(refreshToken.userId);

    res.json({
      accessToken,
      user: {
        id: user.id,
        email: user.email,
        hasPassword: user.passwordHash !== null,
        hasGoogle: user.googleId !== null,
      },
      sessionId: refreshToken.id,
    });
  } catch (error) {
    console.error(error);

    res.status(500).json({
      error: "Internal server error",
    });
  }
});

router.post("/logout", async (req, res) => {
  const token = req.cookies.refreshToken;

  if (token) {
    const hash = hashRefreshToken(token);

    await prisma.refreshToken.deleteMany({
      where: {
        tokenHash: hash,
      },
    });
  }

  res.clearCookie("refreshToken");

  res.sendStatus(204);
});

router.get("/sessions", requireAuth, async (req: AuthenticatedRequest, res) => {
  const sessions = await prisma.refreshToken.findMany({
    where: {
      userId: req.userId,
    },
    select: {
      id: true,
      label: true,
      createdAt: true,
      expiresAt: true,
    },
    orderBy: {
      createdAt: "desc",
    },
  });

  res.json(sessions);
});

router.delete("/sessions/:id", requireAuth, async (req: AuthenticatedRequest, res) => {
    const result = await prisma.refreshToken.deleteMany({
      where: {
        id: req.params.id,
        userId: req.userId,
      },
    });

    if (result.count === 0) {
      res.sendStatus(404);
      return;
    }

    res.sendStatus(204);
});

router.get("/google", (req, res) => {
  const url = googleOAuth2Client.generateAuthUrl({
    access_type: "offline",
    scope: ["openid", "email", "profile"],
  });

  res.redirect(url);
});

router.get("/google/callback", async (req, res) => {
  try {
    const { code } = req.query;

    if (typeof code !== "string") {
      res.status(400).json({
        error: "Missing authorization code",
      });
      return;
    }

    // Exchange authorization code for Google tokens
    const { tokens } = await googleOAuth2Client.getToken(code);

    googleOAuth2Client.setCredentials(tokens);

    // Get Google account information
    const oauth2 = google.oauth2({
      auth: googleOAuth2Client,
      version: "v2",
    });

    const { data } = await oauth2.userinfo.get();

    if (!data.id || !data.email) {
      res.status(400).json({
        error: "Google account information is incomplete",
      });
      return;
    }

    // Find user by Google ID
    let user = await prisma.user.findUnique({
      where: {
        googleId: data.id,
      },
    });

    // Google account doesn't exist yet
    if (!user) {
      // Check whether an account already exists with this email
      user = await prisma.user.findUnique({
        where: {
          email: data.email,
        },
      });

      if (user) {
        // Link Google to existing account
        user = await prisma.user.update({
          where: {
            id: user.id,
          },
          data: {
            googleId: data.id,
          },
        });
      } else {
        // Create new account
        user = await prisma.user.create({
          data: {
            email: data.email,
            googleId: data.id,
          },
        });
      }
    }

    // Create our application's refresh token
    const refreshToken = generateRefreshToken();
    const tokenHash = hashRefreshToken(refreshToken);
    const expiresAt = getRefreshExpiration();

    await prisma.refreshToken.create({
      data: {
        userId: user.id,
        tokenHash,
        expiresAt,
        label: "Google login",
      },
    });

    // Create our application's access token
    // const accessToken = createAccessToken(user.id);

    // Store refresh token in HttpOnly cookie
    res.cookie("refreshToken", refreshToken, {
      httpOnly: true,
      secure: false,
      sameSite: "lax",
      expires: expiresAt,
    });

    // Redirect to React
    res.redirect("http://localhost:8080/oauth/success");
  } catch (error) {
    console.error(error);

    res.status(500).json({
      error: "Google OAuth failed",
    });
  }
});

router.post("/change-password", requireAuth, async (req: AuthenticatedRequest, res) => {
    try {
      const parsed = changePasswordSchema.safeParse(req.body);

      if (!parsed.success) {
        res.status(400).json({
          error: parsed.error.issues,
        });
        return;
      }

      const { currentPassword, newPassword } = parsed.data;

      if (typeof newPassword !== "string" || newPassword.length < 8) {
        res.status(400).json({
          error: "New password must be at least 8 characters",
        });
        return;
      }

      const user = await prisma.user.findUnique({
        where: {
          id: req.userId,
        },
      });

      if (!user) {
        res.status(404).json({
          error: "User not found",
        });
        return;
      }

      // Existing password account
      if (user.passwordHash) {
        if (typeof currentPassword !== "string") {
          res.status(400).json({
            error: "Current password is required",
          });
          return;
        }

        const valid = await bcrypt.compare(currentPassword, user.passwordHash);

        if (!valid) {
          res.status(401).json({
            error: "Current password is incorrect",
          });
          return;
        }
      }

      const passwordHash = await bcrypt.hash(newPassword, 12);

      await prisma.user.update({
        where: {
          id: user.id,
        },
        data: {
          passwordHash,
        },
      });

      await prisma.user.update({
        where: { id: user.id },
        data: { passwordHash },
      });

      res.json({
        message: "Password updated successfully",
      });
    } catch (error) {
      console.error(error);

      res.status(500).json({
        error: "Internal server error",
      });
    }
});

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
