import type { NextFunction, Request, Response } from "express";
import jwt from "jsonwebtoken";

const JWT_SECRET = process.env.JWT_SECRET ?? "";

if (!JWT_SECRET) {
  throw new Error("JWT_SECRET is not set");
}

export interface AuthenticatedRequest extends Request {
  userId?: string;
  isGuest?: boolean;
}

export function requireAuth(
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction,
) {
  const authorization = req.headers.authorization;

  if (!authorization?.startsWith("Bearer ")) {
    res.status(401).json({ error: "Unauthorized" });
    return;
  }

  const token = authorization.slice("Bearer ".length);

  try {
    const payload = jwt.verify(token, JWT_SECRET);

    if (typeof payload === "string" || typeof payload.sub !== "string") {
      res.status(401).json({ error: "Invalid token" });
      return;
    }

    req.userId = payload.sub;
    req.isGuest = payload.isGuest === true;

    next();
  } catch {
    res.status(401).json({ error: "Invalid or expired token" });
  }
}

export function requireAccount(
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction,
) {
  requireAuth(req, res, () => {
    if (req.isGuest) {
      res.status(403).json({ error: "Guest accounts cannot use this feature" });
      return;
    }

    next();
  });
}
