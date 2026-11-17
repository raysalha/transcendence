import jwt from "jsonwebtoken";

const JWT_SECRET = process.env.JWT_SECRET ?? "";

// Fail fast when the secret is missing.
if (!JWT_SECRET) throw new Error("JWT_SECRET is not set");

export function createAccessToken(userId: string): string {
  return jwt.sign({ sub: userId }, JWT_SECRET, { expiresIn: "15m" });
}

// Verify an access token and return its user id, or null when invalid/expired.
export function verifyAccessToken(token: string): string | null {
  try {
    const payload = jwt.verify(token, JWT_SECRET);

    if (typeof payload === "string" || typeof payload.sub !== "string") return null;

    return payload.sub;
  } catch {
    return null;
  }
}

export function getRefreshExpiration() {
  const ttlDays = Number(process.env.REFRESH_TOKEN_TTL_DAYS) || 30;

  return new Date(Date.now() + ttlDays * 24 * 60 * 60 * 1000);
}
