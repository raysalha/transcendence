import type { Response } from "express";
import { refreshCookieOptions } from "../config/cookies.js";
import { prisma } from "../prisma.js";
import { emitToUser } from "../realtime.js";
import { createAccessToken, getRefreshExpiration } from "./jwt.js";
import { generateRefreshToken, hashRefreshToken } from "./refresh.js";

// Maximum length of a stored session label.
const MAX_SESSION_LABEL_LENGTH = 100;

// Normalize the optional client-provided session label.
export function sessionLabel(value: unknown, fallback: string | null = "Web Session"): string | null {
  return typeof value === "string" ? value.trim().slice(0, MAX_SESSION_LABEL_LENGTH) : fallback;
}

// Confirm an access token still maps to a live refresh session. Deleting or
// revoking the refresh token therefore invalidates its access token too.
export async function getActiveSession(sessionId: string, userId: string) {
  const session = await prisma.refreshToken.findUnique({
    where: { id: sessionId },
    select: {
      id: true,
      userId: true,
      expiresAt: true,
    },
  });

  if (!session || session.userId !== userId || session.expiresAt.getTime() <= Date.now()) {
    return null;
  }

  return session;
}

// Create a refresh session, set its cookie, and return the access token.
export async function createSession(
  res: Response,
  userId: string,
  label: string | null,
  isGuest = false,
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

  // Other tabs/devices signed into this account should update their session list.
  emitToUser(userId, "sessions:changed", { userId });

  return {
    accessToken: createAccessToken(userId, session.id, isGuest),
    sessionId: session.id,
  };
}
