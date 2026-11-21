import { Router } from "express";
import bcrypt from "bcrypt";
import { prisma } from "../../prisma.js";
import { formatZodError, registerSchema } from "../../schemas/auth.js";
import { createSession, sessionLabel } from "../../utils/session.js";
import { publicUserSelect, toPublicUser } from "../../utils/user.js";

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

    const { displayName, username, email, password, acceptedLegal } = result.data;
    const normalizedUsername = username.trim().toLowerCase();
    const normalizedEmail = email.trim().toLowerCase();

    const existingUser = await prisma.user.findUnique({ where: { username: normalizedUsername } });
    const existingEmail = await prisma.user.findFirst({
      where: { email: { equals: normalizedEmail, mode: "insensitive" } },
    });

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
        email: normalizedEmail,
        passwordHash,
        termsAcceptedAt: acceptedLegal ? new Date() : null,
      },
      select: publicUserSelect,
    });

    const { accessToken, sessionId } = await createSession(res, user.id, sessionLabel(req.body.sessionLabel));

    res.status(201).json({
      accessToken,
      user: toPublicUser(user),
      sessionId,
    });
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Internal server error" });
  }
});

export default router;
