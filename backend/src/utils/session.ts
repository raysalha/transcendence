import type { Response } from "express";
import { refreshCookieOptions } from "../config/cookies.js";
import { prisma } from "../prisma.js";
import { createAccessToken, getRefreshExpiration } from "./jwt.js";
import { generateRefreshToken, hashRefreshToken } from "./refresh.js";

// Maximum length of a stored session label.
const MAX_SESSION_LABEL_LENGTH = 100;

// Normalize the optional client-provided session label.
export function sessionLabel(value: unknown, fallback: string | null = "Web Session"): string | null {
  return typeof value === "string" ? value.trim().slice(0, MAX_SESSION_LABEL_LENGTH) : fallback;
}

// Create a refresh session, set its cookie, and return the access token.
export async function createSession(
  res: Response,
  userId: string,
  label: string | null,
  isGuest = false
): Promise<{ accessToken: string; sessionId: string }> {
  const refreshToken = generateRefreshToken();
  const expiresAt = getRefreshExpiration();

  const session = await prisma.refreshToken.create({
    data: {
      userId,
      tokenHash: hashRefreshToken(refreshToken),
      expiresAt,
      label,
    },
    select: { id: true },
  });

  res.cookie("refreshToken", refreshToken, {
    ...refreshCookieOptions,
    expires: expiresAt,
  });

  return {
    accessToken: createAccessToken(userId, isGuest),
    sessionId: session.id,
  };
}
