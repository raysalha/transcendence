import { Router } from "express";
import bcrypt from "bcrypt";
import { prisma } from "../prisma.js";
import { registerSchema, loginSchema } from "../schemas/auth.js";
import { createAccessToken, getRefreshExpiration } from "../utils/jwt.js";
import { generateRefreshToken, hashRefreshToken } from "../utils/refresh.js";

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

    const accessToken = createAccessToken(user.id);
    const refreshToken = generateRefreshToken();
    const refreshHash = hashRefreshToken(refreshToken);
    const expiresAt = getRefreshExpiration();

    await prisma.refreshToken.create({
      data: {
        userId: user.id,
        tokenHash: refreshHash,
        expiresAt,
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

    const storedToken = await prisma.refreshToken.findUnique({
      where: {
        tokenHash: hash,
      },
    });

    if (!storedToken) {
      res.status(401).json({
        error: "Invalid refresh token",
      });
      return;
    }

    if (storedToken.expiresAt < new Date()) {
      await prisma.refreshToken.delete({
        where: {
          id: storedToken.id,
        },
      });

      res.status(401).json({
        error: "Refresh token expired",
      });
      return;
    }

    await prisma.refreshToken.delete({
      where: {
        id: storedToken.id,
      },
    });

    const newRefreshToken = generateRefreshToken();
    const newHash = hashRefreshToken(newRefreshToken);
    const expiresAt = getRefreshExpiration();

    await prisma.refreshToken.create({
      data: {
        userId: storedToken.userId,
        tokenHash: newHash,
        expiresAt,
      },
    });

    const accessToken = createAccessToken(storedToken.userId);

    res.json({
      accessToken,
    });
    res.cookie("refreshToken", newRefreshToken, {
      httpOnly: true,
      secure: false,
      sameSite: "lax",
      expires: expiresAt,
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

export default router;
