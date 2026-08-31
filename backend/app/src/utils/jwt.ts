import jwt from "jsonwebtoken";

const JWT_SECRET = process.env.JWT_SECRET ?? "";

if (!JWT_SECRET) {
  throw new Error("JWT_SECRET is not set");
}

export function createAccessToken(userId: string): string {
  return jwt.sign(
    {
      sub: userId
    },
    JWT_SECRET,
    {
      expiresIn: "15m"
    }
  );
}

export function getRefreshExpiration() {
  const ttlDays =
    Number(
      process.env.REFRESH_TOKEN_TTL_DAYS
    ) || 30;

  return new Date(
    Date.now() +
      ttlDays *
        24 *
        60 *
        60 *
        1000
  );
}
