import { Router } from "express";
import { prisma } from "../prisma.js";
import { requireAuth, type AuthenticatedRequest } from "../middleware/auth.js";

const router = Router();

router.get(
  "/users/:username",
  requireAuth,
  async (req: AuthenticatedRequest, res) => {
    try {
      const user = await prisma.user.findUnique({
        where: {
          username: req.params.username,
        },
        select: {
          id: true,
          username: true,
          displayName: true,
        },
      });

      if (!user) {
        res.status(404).json({
          error: "User not found",
        });
        return;
      }

      res.json(user);
    } catch (error) {
      console.error(error);

      res.status(500).json({
        error: "Failed to find user",
      });
    }
  }
);

export default router;