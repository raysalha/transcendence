import type { NextFunction, Request, Response } from "express";
import { verifyAccessToken } from "../utils/jwt.js";

export interface AuthenticatedRequest extends Request {
  userId?: string;
}

export function requireAuth(req: AuthenticatedRequest, res: Response, next: NextFunction) {
  const authorization = req.headers.authorization;

  if (!authorization?.startsWith("Bearer ")) {
    res.status(401).json({ error: "Unauthorized" });
    return;
  }

  const userId = verifyAccessToken(authorization.slice("Bearer ".length));

  if (!userId) {
    res.status(401).json({ error: "Invalid or expired token" });
    return;
  }

  req.userId = userId;

  next();
}
