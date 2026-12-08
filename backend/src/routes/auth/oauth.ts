import { Router } from "express";
import { google } from "googleapis";

import { googleOAuth2Client } from "../../auth/google.js";
import { frontendOrigin } from "../../config/origins.js";
import { prisma } from "../../prisma.js";
import { formatZodError, googleCompleteSchema } from "../../schemas/auth.js";
import { createSession } from "../../utils/session.js";
import {
  createPendingGoogleToken,
  verifyPendingGoogleToken,
  type PendingGoogleIdentity,
} from "../../utils/jwt.js";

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

// Create or link the Google account only after the user accepts the legal terms.
async function findOrCreateGoogleUser(identity: PendingGoogleIdentity) {
  let user = await prisma.user.findUnique({
    where: { googleId: identity.googleId },
  });

  if (!user) {
    user = await prisma.user.findFirst({
      where: { email: { equals: identity.email, mode: "insensitive" } },
    });

    if (user) {
      user = await prisma.user.update({
        where: { id: user.id },
        data: {
          googleId: identity.googleId,
          ...(user.avatarUrl ? {} : { avatarUrl: identity.picture ?? null }),
        },
      });
    } else {
      const username = (await generateUsername(identity.email)).toLowerCase();
      user = await prisma.user.create({
        data: {
          email: identity.email,
          googleId: identity.googleId,
          username,
          avatarUrl: identity.picture ?? null,
        },
      });
    }
  }

  if (!user.termsAcceptedAt) {
    user = await prisma.user.update({
      where: { id: user.id },
      data: { termsAcceptedAt: new Date() },
    });
  }

  return user;
}

const router = Router();

// Start the Google OAuth flow.
router.get("/google", (_req, res) => {
  const url = googleOAuth2Client.generateAuthUrl({
    access_type: "offline",
    scope: ["openid", "email", "profile"],
    // prompt: "select_account",
  });

  res.redirect(url);
});

// Handle the Google callback. Returning users sign in directly; new users see legal terms.
router.get("/google/callback", async (req, res) => {
  try {
    const { code } = req.query;

    if (typeof code !== "string") {
      res.status(400).json({ error: "Missing authorization code" });
      return;
    }

    // Use the registered callback host for redirects carrying sign-in information.
    const callback = URL.parse(process.env.GOOGLE_REDIRECT_URI ?? "");
    const frontend = callback && frontendOrigin(callback);
    if (!frontend) throw new Error("Invalid Google callback URL");

    const { tokens } = await googleOAuth2Client.getToken(code);

    googleOAuth2Client.setCredentials(tokens);

    const oauth2 = google.oauth2({
      auth: googleOAuth2Client,
      version: "v2",
    });

    const { data } = await oauth2.userinfo.get();

    if (!data.id || !data.email) {
      res.status(400).json({ error: "Google account information is incomplete" });
      return;
    }

    const identity = {
      googleId: data.id,
      email: data.email.toLowerCase(),
      picture: data.picture ?? null,
    };

    const existingUser =
      (await prisma.user.findUnique({ where: { googleId: identity.googleId } })) ??
      (await prisma.user.findFirst({
        where: { email: { equals: identity.email, mode: "insensitive" } },
      }));

    // Returning users have already accepted the terms, so finish sign-in directly.
    if (existingUser?.termsAcceptedAt) {
      const user = await findOrCreateGoogleUser(identity);

      await createSession(res, user.id, "Google login");
      res.redirect(`${frontend}/oauth/success`);
      return;
    }

    const pendingToken = createPendingGoogleToken(identity);

    // The token is in the fragment so it is never sent in this redirect's HTTP request.
    res.redirect(`${frontend}/accept-terms#google=${encodeURIComponent(pendingToken)}`);
  } catch (error) {
    console.error(error);

    res.status(500).json({ error: "Google OAuth failed" });
  }
});

// Finish Google signup after the acceptance screen.
router.post("/google/complete", async (req, res) => {
  try {
    const result = googleCompleteSchema.safeParse(req.body);

    if (!result.success) {
      res.status(400).json({
        error: formatZodError(result.error),
        details: result.error.issues,
      });
      return;
    }

    const identity = verifyPendingGoogleToken(result.data.pendingToken);

    if (!identity) {
      res.status(400).json({ error: "Google sign-in expired. Please try again." });
      return;
    }

    const user = await findOrCreateGoogleUser(identity);

    await createSession(res, user.id, "Google login");

    res.status(200).json({ ok: true });
  } catch (error) {
    console.error(error);

    res.status(500).json({ error: "Google sign-in failed" });
  }
});

export default router;
