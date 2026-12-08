import type { NextFunction, Request, Response } from "express";
import { verifyAccessToken } from "../utils/jwt.js";
import { getActiveSession } from "../utils/session.js";

export interface AuthenticatedRequest extends Request {
  userId?: string;
  sessionId?: string;
  isGuest?: boolean;
}

export async function requireAuth(req: AuthenticatedRequest, res: Response, next: NextFunction) {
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

  const session = await getActiveSession(identity.sessionId, identity.userId);

  if (!session) {
    res.status(401).json({ error: "Session expired or revoked" });
    return;
  }

  req.userId = identity.userId;
  req.sessionId = identity.sessionId;
  req.isGuest = identity.isGuest;

  next();
}

export async function requireAccount(
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction,
) {
  await requireAuth(req, res, () => {
    if (req.isGuest) {
      res.status(403).json({ error: "Guest accounts cannot use this feature" });
      return;
    }

    next();
  });
}
