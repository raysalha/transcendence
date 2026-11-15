import { Router } from "express";
import { refreshCookieOptions } from "../../config/cookies.js";
import { prisma } from "../../prisma.js";
import { getRefreshExpiration } from "../../utils/jwt.js";
import { generateRefreshToken, hashRefreshToken } from "../../utils/refresh.js";
import { googleOAuth2Client } from "../../auth/google.js";
import { google } from "googleapis";

function randomDigits() {
  return Math.floor(1000 + Math.random() * 9000).toString();
}

async function generateUsername(email: string) {
  const base = email.split("@")[0];

  while (true) {
    const username = `${base}_${randomDigits()}`;

    const existing = await prisma.user.findUnique({
      where: {
        username,
      },
      select: {
        id: true,
      },
    });

    if (!existing) {
      return username;
    }
  }
}

const router = Router();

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
      res.status(400).json({ error: "Missing authorization code" });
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
      where: { googleId: data.id },
    });

    // Google account doesn't exist yet
    if (!user) {
      // Check whether an account already exists with this email
      user = await prisma.user.findUnique({
        where: { email: data.email },
      });

      if (user) {
        // Link Google to existing account. Keep a custom avatar if one exists.
        user = await prisma.user.update({
          where: { id: user.id },
          data: {
            googleId: data.id,
            ...(user.avatarUrl ? {} : { avatarUrl: data.picture ?? null }),
          },
        });
      } else {
        // Create new account
        const username = (await generateUsername(data.email)).toLowerCase();
        user = await prisma.user.create({
          data: {
            email: data.email,
            googleId: data.id,
            username: username,
            avatarUrl: data.picture ?? null,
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
      ...refreshCookieOptions,
      expires: expiresAt,
    });

    // Redirect to React
    res.redirect(process.env.FRONTEND_URL + "/oauth/success");
  } catch (error) {
    console.error(error);

    res.status(500).json({ error: "Google OAuth failed" });
  }
});

export default router;
