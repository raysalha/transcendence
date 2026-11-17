import jwt from "jsonwebtoken";

const JWT_SECRET = process.env.JWT_SECRET ?? "";

if (!JWT_SECRET) {
  throw new Error("JWT_SECRET is not set");
}

export interface AccessTokenIdentity {
  userId: string;
  isGuest: boolean;
}

export function verifyAccessToken(token: string): AccessTokenIdentity | null {
  try {
    const payload = jwt.verify(token, JWT_SECRET);

    if (typeof payload === "string" || typeof payload.sub !== "string") {
      return null;
    }

    return {
      userId: payload.sub,
      isGuest: payload.isGuest === true,
    };
  } catch {
    return null;
  }
}
