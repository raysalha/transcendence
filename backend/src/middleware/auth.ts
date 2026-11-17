import type { NextFunction, Request, Response } from "express";
import { verifyAccessToken } from "../utils/jwt.js";

export interface AuthenticatedRequest extends Request {
  userId?: string;
  isGuest?: boolean;
}

export function requireAuth(req: AuthenticatedRequest, res: Response, next: NextFunction) {
  const authorization = req.headers.authorization;

  if (!authorization?.startsWith("Bearer ")) {
    res.status(401).json({ error: "Unauthorized" });
    return;
  }

  const identity = verifyAccessToken(authorization.slice("Bearer ".length));

  if (!identity) {
    res.status(401).json({ error: "Invalid or expired token" });
    return;
  }

  req.userId = identity.userId;
  req.isGuest = identity.isGuest;

  next();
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
