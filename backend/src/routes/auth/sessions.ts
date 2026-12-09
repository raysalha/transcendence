import { Router } from "express";
import bcrypt from "bcrypt";
import { prisma } from "../../prisma.js";
import { AuthenticatedRequest, requireAccount } from "../../middleware/auth.js";
import { changePasswordSchema } from "../../schemas/auth.js";
import { emitToUser } from "../../realtime.js";
import { forceDisconnectSession } from "../../utils/cleanup.js";

const router = Router();

router.get("/sessions", requireAccount, async (req: AuthenticatedRequest, res) => {
  const sessions = await prisma.refreshToken.findMany({
    where: { userId: req.userId },
    select: {
      id: true,
      label: true,
      createdAt: true,
      expiresAt: true,
    },
    orderBy: { createdAt: "desc" },
  });

  res.json(sessions);
});

router.delete("/sessions/:id", requireAccount, async (req: AuthenticatedRequest, res) => {
  const sessionId = Array.isArray(req.params.id) ? req.params.id[0] : req.params.id;

  const result = await prisma.refreshToken.deleteMany({
    where: {
      id: sessionId,
      userId: req.userId,
    },
  });

  if (result.count === 0) {
    res.sendStatus(404);
    return;
  }

  if (req.userId) {
    emitToUser(req.userId, "sessions:changed", { userId: req.userId });
  }

  // The deleted refresh token is what binds the access token to a live session,
  // so no further request from it will authenticate. Drop live connections too.
  forceDisconnectSession(sessionId);

  res.sendStatus(204);
});

router.post("/change-password", requireAccount, async (req: AuthenticatedRequest, res) => {
  try {
    const parsed = changePasswordSchema.safeParse(req.body);

    if (!parsed.success) {
      res.status(400).json({ error: parsed.error.issues });
      return;
    }

    const { currentPassword, newPassword } = parsed.data;

    if (typeof newPassword !== "string" || newPassword.length < 8) {
      res.status(400).json({
        error: "New password must be at least 8 characters",
      });
      return;
    }

    const user = await prisma.user.findUnique({ where: { id: req.userId } });

    if (!user) {
      res.status(404).json({ error: "User not found" });
      return;
    }

    // Existing password accounts must prove the current password; Google-only
    // accounts have none and can set an initial password directly.
    if (user.passwordHash) {
      if (typeof currentPassword !== "string") {
        res.status(400).json({ error: "Current password is required" });
        return;
      }

      const valid = await bcrypt.compare(currentPassword, user.passwordHash);

      if (!valid) {
        res.status(401).json({ error: "Current password is incorrect" });
        return;
      }
    }

    const passwordHash = await bcrypt.hash(newPassword, 12);

    await prisma.user.update({
      where: { id: user.id },
      data: { passwordHash },
    });

    res.json({ message: "Password updated successfully" });
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Internal server error" });
  }
});

export default router;
