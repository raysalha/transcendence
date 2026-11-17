import { Router } from "express";
import { prisma } from "../prisma.js";
import { requireAccount, type AuthenticatedRequest } from "../middleware/auth.js";
import { friendshipWhere } from "../utils/friendships.js";
import { routeParam } from "../utils/http.js";

const router = Router();

router.get("/messages/:userId", requireAccount, async (req: AuthenticatedRequest, res) => {
  try {
    const currentUserId = req.userId;
    const otherUserId = routeParam(req.params.userId);

    if (!currentUserId) {
      res.status(401).json({ error: "Unauthorized" });
      return;
    }

    if (currentUserId === otherUserId) {
      res.status(400).json({ error: "You cannot open a chat with yourself" });
      return;
    }

    // Only allow users who are already friends.
    const friendship = await prisma.friendRequest.findFirst({
      where: friendshipWhere(currentUserId, otherUserId, "ACCEPTED"),
      select: { id: true },
    });

    if (!friendship) {
      res.status(403).json({ error: "You can only view conversations with friends" });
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
      orderBy: { createdAt: "asc" },
    });

    res.json(messages);
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to get messages" });
  }
});

export default router;
