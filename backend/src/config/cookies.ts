import type { CookieOptions } from "express";

/**
 * The refresh token lives on the API origin. Production reaches the API over
 * HTTPS through Cloudflare, and development does the same through the local
 * nginx TLS proxy, so the cookie is `Secure` in both cases.
 */
export const refreshCookieOptions: CookieOptions = {
  httpOnly: true,
  secure: process.env.NODE_ENV === "production" || process.env.COOKIE_SECURE === "true",
  sameSite: "lax",
  path: "/",
};
