import type { CookieOptions } from "express";

/**
 * The refresh token lives on the API origin. In production that origin is only
 * reachable over HTTPS (through Cloudflare), so the cookie must be `Secure`.
 * Development still runs over plain HTTP on localhost.
 */
export const refreshCookieOptions: CookieOptions = {
  httpOnly: true,
  secure: process.env.NODE_ENV === "production",
  sameSite: "lax",
  path: "/",
};
