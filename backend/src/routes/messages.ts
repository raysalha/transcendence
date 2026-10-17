import { Router } from "express";
import { prisma } from "../prisma.js";
import { requireAuth } from "../middleware/auth.js";

const router = Router();

router.get("/messages/:userId", requireAuth, async (req, res) => {
  try {
    const currentUserId = req.userId;
    const otherUserId = req.params.userId;

    if (!currentUserId) {
      res.status(401).json({
        error: "Unauthorized",
      });
      return;
    }

    if (currentUserId === otherUserId) {
      res.status(400).json({
        error: "You cannot open a chat with yourself",
      });
      return;
    }

    // Only allow users who are already friends.
    const friendship = await prisma.friendRequest.findFirst({
      where: {
        status: "ACCEPTED",
        OR: [
          {
            senderId: currentUserId,
            receiverId: otherUserId,
          },
          {
            senderId: otherUserId,
            receiverId: currentUserId,
          },
        ],
      },
      select: {
        id: true,
      },
    });

    if (!friendship) {
      res.status(403).json({
        error: "You can only view conversations with friends",
      });
      return;
    }

    const messages = await prisma.message.findMany({
      where: {
        OR: [
          {
            senderId: currentUserId,
            receiverId: otherUserId,
          },
          {
            senderId: otherUserId,
            receiverId: currentUserId,
          },
        ],
      },
      orderBy: {
        createdAt: "asc",
      },
    });

    res.json(messages);
  } catch (error) {
    console.error(error);

    res.status(500).json({
      error: "Failed to get messages",
    });
  }
});

export default router;
