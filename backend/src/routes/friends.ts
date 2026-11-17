import { Router } from "express";
import { prisma } from "../prisma.js";
import { requireAccount } from "../middleware/auth.js";

const router = Router();

// Search users by username
router.get("/users/search", requireAccount, async (req, res) => {
  try {
    const currentUserId = req.userId;
    const username = String(req.query.username ?? "").trim();

    if (!currentUserId) {
      res.status(401).json({ error: "Unauthorized" });
      return;
    }

    if (username.length < 2) {
      res.status(400).json({ error: "Username search must contain at least 2 characters" });
      return;
    }

    const users = await prisma.user.findMany({
      where: {
        id: { not: currentUserId },
        isGuest: false,
        username: {
          contains: username,
          mode: "insensitive",
        },
      },
      select: {
        id: true,
        username: true,
        displayName: true,
        avatarUrl: true,
      },
      take: 20,
    });

    res.json(users);
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to search users" });
  }
});

// Send a friend request
router.post("/friends/requests/:userId", requireAccount, async (req, res) => {
  try {
    const currentUserId = req.userId;
    const receiverId = req.params.userId;

    if (!currentUserId) {
      res.status(401).json({ error: "Unauthorized" });
      return;
    }

    if (currentUserId === receiverId) {
      res.status(400).json({ error: "You cannot add yourself" });
      return;
    }

    const receiver = await prisma.user.findFirst({
      where: { id: receiverId, isGuest: false },
      select: { id: true },
    });

    if (!receiver) {
      res.status(404).json({ error: "User not found" });
      return;
    }

    const existingRequest = await prisma.friendRequest.findFirst({
      where: {
        OR: [
          { senderId: currentUserId, receiverId },
          { senderId: receiverId, receiverId: currentUserId },
        ],
      },
    });

    if (existingRequest?.status === "ACCEPTED") {
      res.status(409).json({ error: "You are already friends" });
      return;
    }

    if (existingRequest?.status === "PENDING") {
      if (existingRequest.senderId === receiverId && existingRequest.receiverId === currentUserId) {
        // Accept the incoming request instead of creating a duplicate.
        const acceptedRequest = await prisma.friendRequest.update({
          where: { id: existingRequest.id },
          data: { status: "ACCEPTED" },
        });

        res.json(acceptedRequest);
        return;
      }

      res.status(409).json({ error: "A friend request is already pending" });
      return;
    }

    // Reuse a declined request if one exists.
    if (existingRequest?.status === "DECLINED") {
      const request = await prisma.friendRequest.update({
        where: { id: existingRequest.id },
        data: {
          senderId: currentUserId,
          receiverId,
          status: "PENDING",
        },
      });

      res.json(request);
      return;
    }

    // Otherwise, create a new request.
    const request = await prisma.friendRequest.create({
      data: {
        senderId: currentUserId,
        receiverId,
      },
    });

    res.status(201).json(request);
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to send friend request" });
  }
});

// Get incoming friend requests
router.get("/friends/requests/incoming", requireAccount, async (req, res) => {
  try {
    const currentUserId = req.userId;

    if (!currentUserId) {
      res.status(401).json({ error: "Unauthorized" });
      return;
    }

    const requests = await prisma.friendRequest.findMany({
      where: {
        receiverId: currentUserId,
        status: "PENDING",
      },
      include: {
        sender: {
          select: {
            id: true,
            username: true,
            displayName: true,
            avatarUrl: true,
          },
        },
      },
      orderBy: { createdAt: "desc" },
    });

    res.json(requests);
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to get incoming requests" });
  }
});

// Get outgoing friend requests
router.get("/friends/requests/outgoing", requireAccount, async (req, res) => {
  try {
    const currentUserId = req.userId;

    if (!currentUserId) {
      res.status(401).json({ error: "Unauthorized" });
      return;
    }

    const requests = await prisma.friendRequest.findMany({
      where: {
        senderId: currentUserId,
        status: "PENDING",
      },
      include: {
        receiver: {
          select: {
            id: true,
            username: true,
            displayName: true,
            avatarUrl: true,
          },
        },
      },
      orderBy: { createdAt: "desc" },
    });

    res.json(requests);
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to get outgoing requests" });
  }
});

// Accept a friend request
router.patch("/friends/requests/:requestId/accept", requireAccount, async (req, res) => {
  try {
    const currentUserId = req.userId;
    const requestId = req.params.requestId;

    if (!currentUserId) {
      res.status(401).json({ error: "Unauthorized" });
      return;
    }

    const request = await prisma.friendRequest.findUnique({
      where: { id: requestId },
    });

    if (!request || request.receiverId !== currentUserId) {
      res.status(404).json({ error: "Friend request not found" });
      return;
    }

    if (request.status !== "PENDING") {
      res.status(409).json({ error: "Friend request is no longer pending" });
      return;
    }

    const updatedRequest = await prisma.friendRequest.update({
      where: { id: requestId },
      data: { status: "ACCEPTED" },
    });

    res.json(updatedRequest);
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to accept friend request" });
  }
});

// Decline a friend request
router.patch("/friends/requests/:requestId/decline", requireAccount, async (req, res) => {
  try {
    const currentUserId = req.userId;
    const requestId = req.params.requestId;

    if (!currentUserId) {
      res.status(401).json({ error: "Unauthorized" });
      return;
    }

    const request = await prisma.friendRequest.findUnique({
      where: { id: requestId },
    });

    if (!request || request.receiverId !== currentUserId) {
      res.status(404).json({ error: "Friend request not found" });
      return;
    }

    if (request.status !== "PENDING") {
      res.status(409).json({ error: "Friend request is no longer pending" });
      return;
    }

    const updatedRequest = await prisma.friendRequest.update({
      where: { id: requestId },
      data: { status: "DECLINED" },
    });

    res.json(updatedRequest);
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to decline friend request" });
  }
});

// List accepted friends
router.get("/friends", requireAccount, async (req, res) => {
  try {
    const currentUserId = req.userId;

    if (!currentUserId) {
      res.status(401).json({ error: "Unauthorized" });
      return;
    }

    const friendships = await prisma.friendRequest.findMany({
      where: {
        status: "ACCEPTED",
        OR: [{ senderId: currentUserId }, { receiverId: currentUserId }],
      },
      include: {
        sender: {
          select: {
            id: true,
            username: true,
            displayName: true,
            avatarUrl: true,
          },
        },
        receiver: {
          select: {
            id: true,
            username: true,
            displayName: true,
            avatarUrl: true,
          },
        },
      },
      orderBy: { updatedAt: "desc" },
    });

    const friends = friendships.map((friendship) =>
      friendship.senderId === currentUserId ? friendship.receiver : friendship.sender
    );

    res.json(friends);
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to get friends" });
  }
});

// Remove a friend
router.delete("/friends/:userId", requireAccount, async (req, res) => {
  try {
    const currentUserId = req.userId;
    const otherUserId = req.params.userId;

    if (!currentUserId) {
      res.status(401).json({ error: "Unauthorized" });
      return;
    }

    if (currentUserId === otherUserId) {
      res.status(400).json({ error: "You cannot remove yourself" });
      return;
    }

    const friendship = await prisma.friendRequest.findFirst({
      where: {
        status: "ACCEPTED",
        OR: [
          { senderId: currentUserId, receiverId: otherUserId },
          { senderId: otherUserId, receiverId: currentUserId },
        ],
      },
    });

    if (!friendship) {
      res.status(404).json({ error: "Friendship not found" });
      return;
    }

    await prisma.friendRequest.delete({
      where: { id: friendship.id },
    });

    res.status(204).send();
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to remove friend" });
  }
});

export default router;
