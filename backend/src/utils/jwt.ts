import jwt from "jsonwebtoken";

const JWT_SECRET = process.env.JWT_SECRET ?? "";

// Fail fast when the secret is missing.
if (!JWT_SECRET) throw new Error("JWT_SECRET is not set");

export interface AccessTokenIdentity {
  userId: string;
  isGuest: boolean;
}

export function createAccessToken(userId: string, isGuest = false): string {
  return jwt.sign({ sub: userId, isGuest }, JWT_SECRET, { expiresIn: "15m" });
}

// Verify an access token and return the identity it carries, or null when invalid/expired.
export function verifyAccessToken(token: string): AccessTokenIdentity | null {
  try {
    const payload = jwt.verify(token, JWT_SECRET);

    if (typeof payload === "string" || typeof payload.sub !== "string") return null;

    return {
      userId: payload.sub,
      isGuest: payload.isGuest === true,
    };
  } catch {
    return null;
  }
}

export function getRefreshExpiration() {
  const ttlDays = Number(process.env.REFRESH_TOKEN_TTL_DAYS) || 30;

  return new Date(Date.now() + ttlDays * 24 * 60 * 60 * 1000);
}
