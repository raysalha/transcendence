import { Router } from "express";
import { prisma } from "../prisma.js";
import { emitToUser } from "../realtime.js";
import { requireAccount, type AuthenticatedRequest } from "../middleware/auth.js";
import { friendUserSelect, friendshipWhere } from "../utils/friendships.js";
import { routeParam } from "../utils/http.js";

const router = Router();

// Load a friend request together with both players' public profiles so clients
// can update their lists and notifications without another round trip.
function findRequestWithUsers(id: string) {
  return prisma.friendRequest.findUnique({
    where: { id },
    include: {
      sender: { select: friendUserSelect },
      receiver: { select: friendUserSelect },
    },
  });
}

async function notifyRequest(
  requestId: string,
  event: "friend_request:new" | "friend_request:updated",
) {
  const request = await findRequestWithUsers(requestId);

  if (!request) return;

  emitToUser(request.senderId, event, { request });
  emitToUser(request.receiverId, event, { request });
}

// Search users by username
router.get("/users/search", requireAccount, async (req: AuthenticatedRequest, res) => {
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
      select: friendUserSelect,
      take: 20,
    });

    res.json(users);
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to search users" });
  }
});

// Send a friend request
router.post("/friends/requests/:userId", requireAccount, async (req: AuthenticatedRequest, res) => {
  try {
    const currentUserId = req.userId;
    const receiverId = routeParam(req.params.userId);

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
      where: friendshipWhere(currentUserId, receiverId),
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

        await notifyRequest(acceptedRequest.id, "friend_request:updated");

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

      await notifyRequest(request.id, "friend_request:new");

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

    await notifyRequest(request.id, "friend_request:new");

    res.status(201).json(request);
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to send friend request" });
  }
});

// Get incoming friend requests
router.get("/friends/requests/incoming", requireAccount, async (req: AuthenticatedRequest, res) => {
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
          select: friendUserSelect,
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
router.get("/friends/requests/outgoing", requireAccount, async (req: AuthenticatedRequest, res) => {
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
          select: friendUserSelect,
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
router.patch("/friends/requests/:requestId/accept", requireAccount, async (req: AuthenticatedRequest, res) => {
  try {
    const currentUserId = req.userId;
    const requestId = routeParam(req.params.requestId);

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

    await notifyRequest(updatedRequest.id, "friend_request:updated");

    res.json(updatedRequest);
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to accept friend request" });
  }
});

// Decline a friend request
router.patch("/friends/requests/:requestId/decline", requireAccount, async (req: AuthenticatedRequest, res) => {
  try {
    const currentUserId = req.userId;
    const requestId = routeParam(req.params.requestId);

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

    await notifyRequest(updatedRequest.id, "friend_request:updated");

    res.json(updatedRequest);
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to decline friend request" });
  }
});

// List accepted friends
router.get("/friends", requireAccount, async (req: AuthenticatedRequest, res) => {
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
          select: friendUserSelect,
        },
        receiver: {
          select: friendUserSelect,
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
router.delete("/friends/:userId", requireAccount, async (req: AuthenticatedRequest, res) => {
  try {
    const currentUserId = req.userId;
    const otherUserId = routeParam(req.params.userId);

    if (!currentUserId) {
      res.status(401).json({ error: "Unauthorized" });
      return;
    }

    if (currentUserId === otherUserId) {
      res.status(400).json({ error: "You cannot remove yourself" });
      return;
    }

    const friendship = await prisma.friendRequest.findFirst({
      where: friendshipWhere(currentUserId, otherUserId, "ACCEPTED"),
      select: { id: true },
    });

    if (!friendship) {
      res.status(404).json({ error: "Friendship not found" });
      return;
    }

    await prisma.friendRequest.delete({
      where: { id: friendship.id },
    });

    emitToUser(currentUserId, "friend:removed", { userId: currentUserId, otherUserId });
    emitToUser(otherUserId, "friend:removed", { userId: currentUserId, otherUserId });

    res.status(204).send();
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to remove friend" });
  }
});

export default router;
