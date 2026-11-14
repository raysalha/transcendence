import { Router } from "express";
import bcrypt from "bcrypt";
import { prisma } from "../../prisma.js";
import { formatZodError, registerSchema } from "../../schemas/auth.js";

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
        createdAt: true,
      },
    });

    res.status(201).json({ user });
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Internal server error" });
  }
});

export default router;
