import { Router } from "express";
import bcrypt from "bcrypt";
import { pool } from "../db.js";
import { registerSchema, loginSchema } from "../schemas/auth.js";
import { createAccessToken, getRefreshExpiration } from "../utils/jwt.js";
import { generateRefreshToken, hashRefreshToken } from "../utils/refresh.js";

const router = Router();

router.post("/register", async (req, res) => {
  try {
    // Validate request body
    const result = registerSchema.safeParse(req.body);

    if (!result.success) {
      res.status(400).json({
        error: "Invalid input",
        details: result.error.issues,
      });
      return;
    }

    const { email, password } = result.data;

    // Check whether user already exists
    const existingUser = await pool.query(
      "SELECT id FROM users WHERE email = $1",
      [email],
    );

    if (existingUser.rowCount !== 0) {
      res.status(409).json({
        error: "Email already registered",
      });
      return;
    }

    // Hash password
    const passwordHash = await bcrypt.hash(password, 12);

    // Create user
    const user = await pool.query(
      `
      INSERT INTO users (
        id,
        email,
        password_hash
      )
      VALUES (
        gen_random_uuid(),
        $1,
        $2
      )
      RETURNING id, email, created_at
      `,
      [email, passwordHash],
    );

    res.status(201).json({
      user: user.rows[0],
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

    const userResult = await pool.query(
      `
      SELECT
        id,
        email,
        password_hash,
        two_factor_enabled
      FROM users
      WHERE email = $1
      `,
      [email],
    );

    if (userResult.rowCount === 0) {
      res.status(401).json({
        error: "Invalid email or password", // User doesn't exist
      });
      return;
    }

    const user = userResult.rows[0];

    if (!user.password_hash) {
      res.status(401).json({
        error: "Invalid email or password", // No password
      });
      return;
    }

    const passwordMatches = await bcrypt.compare(password, user.password_hash);

    if (!passwordMatches) {
      res.status(401).json({
        error: "Invalid email or password", // Incorrect password
      });
      return;
    }

    const accessToken = createAccessToken(user.id);
    const refreshToken = generateRefreshToken();
    const refreshHash = hashRefreshToken(refreshToken);
    const expiresAt = getRefreshExpiration();

    await pool.query(
      `
      INSERT INTO refresh_tokens (
        id,
        user_id,
        token_hash,
        expires_at
      )
      VALUES (
        gen_random_uuid(),
        $1,
        $2,
        $3
      )
      `,
      [user.id, refreshHash, expiresAt],
    );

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

    const result = await pool.query(
      `
          SELECT
            user_id,
            expires_at
          FROM refresh_tokens
          WHERE token_hash = $1
          `,
      [hash],
    );

    if (result.rowCount === 0) {
      res.status(401).json({
        error: "Invalid refresh token",
      });
      return;
    }

    const row = result.rows[0];

    if (new Date(row.expires_at) < new Date()) {
      res.status(401).json({
        error: "Refresh token expired",
      });
      return;
    }

    const accessToken = createAccessToken(row.user_id);

    res.json({
      accessToken,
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

    await pool.query(
      `
        DELETE FROM refresh_tokens
        WHERE token_hash = $1
        `,
      [hash],
    );
  }

  res.clearCookie("refreshToken");

  res.sendStatus(204);
});

export default router;
