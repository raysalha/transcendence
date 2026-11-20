import { Router } from "express";
import { prisma } from "../../prisma.js";
import { createSession } from "../../utils/session.js";
import { googleOAuth2Client } from "../../auth/google.js";
import { google } from "googleapis";

// Generate a random four-digit suffix for usernames.
function randomDigits() {
  return Math.floor(1000 + Math.random() * 9000).toString();
}

// Generate a unique username from the Google email.
async function generateUsername(email: string) {
  const base = email.split("@")[0];

  while (true) {
    const username = `${base}_${randomDigits()}`;

    const existing = await prisma.user.findUnique({
      where: { username },
      select: { id: true },
    });

    if (!existing) return username;
  }
}

const router = Router();

// Start the Google OAuth flow.
router.get("/google", (_req, res) => {
  const url = googleOAuth2Client.generateAuthUrl({
    access_type: "offline",
    scope: ["openid", "email", "profile"],
  });

  res.redirect(url);
});

// Handle the Google OAuth callback and start a session.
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
      res.status(400).json({ error: "Google account information is incomplete" });
      return;
    }

    const email = data.email.toLowerCase();

    // Find user by Google ID
    let user = await prisma.user.findUnique({
      where: { googleId: data.id },
    });

    // Google account doesn't exist yet
    if (!user) {
      // Check whether an account already exists with this email
      user = await prisma.user.findFirst({
        where: { email: { equals: email, mode: "insensitive" } },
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
            email,
            googleId: data.id,
            username: username,
            avatarUrl: data.picture ?? null,
          },
        });
      }
    }

    await createSession(res, user.id, "Google login");

    // Redirect to React
    res.redirect(process.env.FRONTEND_URL + "/oauth/success");
  } catch (error) {
    console.error(error);

    res.status(500).json({ error: "Google OAuth failed" });
  }
});

export default router;
