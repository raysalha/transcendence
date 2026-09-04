import { Router } from "express";
import { prisma } from "../../prisma.js";
import { AuthenticatedRequest, requireAuth } from "../../middleware/auth.js";
import { changePasswordSchema } from "../../schemas/auth.js";
import bcrypt from "bcrypt";

const router = Router();

router.get("/sessions", requireAuth, async (req: AuthenticatedRequest, res) => {
  const sessions = await prisma.refreshToken.findMany({
    where: {
      userId: req.userId,
    },
    select: {
      id: true,
      label: true,
      createdAt: true,
      expiresAt: true,
    },
    orderBy: {
      createdAt: "desc",
    },
  });

  res.json(sessions);
});

router.delete("/sessions/:id", requireAuth, async (req: AuthenticatedRequest, res) => {
  const result = await prisma.refreshToken.deleteMany({
    where: {
      id: req.params.id,
      userId: req.userId,
    },
  });

  if (result.count === 0) {
    res.sendStatus(404);
    return;
  }

  res.sendStatus(204);
});

router.post("/change-password", requireAuth, async (req: AuthenticatedRequest, res) => {
  try {
    const parsed = changePasswordSchema.safeParse(req.body);

    if (!parsed.success) {
      res.status(400).json({
        error: parsed.error.issues,
      });
      return;
    }

    const { currentPassword, newPassword } = parsed.data;

    if (typeof newPassword !== "string" || newPassword.length < 8) {
      res.status(400).json({
        error: "New password must be at least 8 characters",
      });
      return;
    }

    const user = await prisma.user.findUnique({
      where: {
        id: req.userId,
      },
    });

    if (!user) {
      res.status(404).json({
        error: "User not found",
      });
      return;
    }

    // Existing password account
    if (user.passwordHash) {
      if (typeof currentPassword !== "string") {
        res.status(400).json({
          error: "Current password is required",
        });
        return;
      }

      const valid = await bcrypt.compare(currentPassword, user.passwordHash);

      if (!valid) {
        res.status(401).json({
          error: "Current password is incorrect",
        });
        return;
      }
    }

    const passwordHash = await bcrypt.hash(newPassword, 12);

    await prisma.user.update({
      where: {
        id: user.id,
      },
      data: {
        passwordHash,
      },
    });

    await prisma.user.update({
      where: { id: user.id },
      data: { passwordHash },
    });

    res.json({
      message: "Password updated successfully",
    });
  } catch (error) {
    console.error(error);

    res.status(500).json({
      error: "Internal server error",
    });
  }
});

export default router;
