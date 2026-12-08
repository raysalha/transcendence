import jwt from "jsonwebtoken";

const JWT_SECRET = process.env.JWT_SECRET ?? "";

// Fail fast when the secret is missing.
if (!JWT_SECRET) throw new Error("JWT_SECRET is not set");

export interface AccessTokenIdentity {
  userId: string;
  sessionId: string;
  isGuest: boolean;
}

export interface PendingGoogleIdentity {
  googleId: string;
  email: string;
  picture: string | null;
}

export function createAccessToken(userId: string, sessionId: string, isGuest = false): string {
  return jwt.sign({ sub: userId, sid: sessionId, isGuest }, JWT_SECRET, { expiresIn: "15m" });
}

// Verify an access token and return the identity it carries, or null when invalid/expired.
export function verifyAccessToken(token: string): AccessTokenIdentity | null {
  try {
    const payload = jwt.verify(token, JWT_SECRET);

    if (
      typeof payload === "string" ||
      typeof payload.sub !== "string" ||
      typeof payload.sid !== "string"
    ) {
      return null;
    }

    return {
      userId: payload.sub,
      sessionId: payload.sid,
      isGuest: payload.isGuest === true,
    };
  } catch {
    return null;
  }
}

// Short-lived handoff used after Google account selection but before legal acceptance.
export function createPendingGoogleToken(identity: PendingGoogleIdentity): string {
  return jwt.sign({ ...identity, purpose: "pending_google" }, JWT_SECRET, { expiresIn: "10m" });
}

export function verifyPendingGoogleToken(token: string): PendingGoogleIdentity | null {
  try {
    const payload = jwt.verify(token, JWT_SECRET);

    if (
      typeof payload === "string" ||
      payload.purpose !== "pending_google" ||
      typeof payload.googleId !== "string" ||
      typeof payload.email !== "string"
    ) {
      return null;
    }

    return {
      googleId: payload.googleId,
      email: payload.email,
      picture: typeof payload.picture === "string" ? payload.picture : null,
    };
  } catch {
    return null;
  }
}

export function getRefreshExpiration() {
  const ttlDays = Number(process.env.REFRESH_TOKEN_TTL_DAYS) || 30;

  return new Date(Date.now() + ttlDays * 24 * 60 * 60 * 1000);
}
