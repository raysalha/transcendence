import { Router } from "express";
import bcrypt from "bcrypt";
import { prisma } from "../prisma.js";
import { requireAccount, requireAuth, type AuthenticatedRequest } from "../middleware/auth.js";
import { isUserOnline } from "../presence.js";
import { deleteAccountSchema, updateProfileSchema } from "../schemas/auth.js";
import { forceDisconnectUser } from "../utils/cleanup.js";
import { deleteLocalAvatar } from "../utils/avatars.js";

const router = Router();

router.get("/users/me/profile", requireAuth, async (req: AuthenticatedRequest, res) => {
  try {
    const currentUserId = req.userId;

    if (!currentUserId) {
      res.status(401).json({ error: "Unauthorized" });
      return;
    }

    const user = await prisma.user.findUnique({
      where: { id: currentUserId },
      select: {
        id: true,
        username: true,
        displayName: true,
        avatarUrl: true,
        passwordHash: true,
        isGuest: true,
        sentFriendRequests: {
          where: { status: "ACCEPTED" },
          select: {
            receiver: {
              select: {
                id: true,
                username: true,
                displayName: true,
                avatarUrl: true,
              },
            },
          },
        },
        receivedFriendRequests: {
          where: { status: "ACCEPTED" },
          select: {
            sender: {
              select: {
                id: true,
                username: true,
                displayName: true,
                avatarUrl: true,
              },
            },
          },
        },
      },
    });

    if (!user) {
      res.status(404).json({ error: "User not found" });
      return;
    }

    const friends = [
      ...user.sentFriendRequests.map((request) => request.receiver),
      ...user.receivedFriendRequests.map((request) => request.sender),
    ];

    res.json({
      id: user.id,
      username: user.username,
      displayName: user.displayName,
      avatarUrl: user.avatarUrl,
      hasPassword: user.passwordHash !== null,
      isGuest: user.isGuest,
      isOnline: isUserOnline(user.id),
      friends: user.isGuest
        ? []
        : friends.map((friend) => ({
            ...friend,
            isOnline: isUserOnline(friend.id),
          })),
      relationship: {
        isOwnProfile: true,
        areFriends: false,
        outgoingRequestPending: false,
        incomingRequestPending: false,
      },
    });
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to get your profile" });
  }
});

router.get("/users/:username/profile", requireAccount, async (req: AuthenticatedRequest, res) => {
  try {
    const currentUserId = req.userId;
    const username = req.params.username;

    if (!currentUserId) {
      res.status(401).json({ error: "Unauthorized" });
      return;
    }

    const user = await prisma.user.findFirst({
      where: { username, isGuest: false },
      select: {
        id: true,
        username: true,
        displayName: true,
        avatarUrl: true,
        sentFriendRequests: {
          where: { status: "ACCEPTED" },
          select: {
            receiver: {
              select: {
                id: true,
                username: true,
                displayName: true,
                avatarUrl: true,
              },
            },
          },
        },
        receivedFriendRequests: {
          where: { status: "ACCEPTED" },
          select: {
            sender: {
              select: {
                id: true,
                username: true,
                displayName: true,
                avatarUrl: true,
              },
            },
          },
        },
      },
    });

    if (!user) {
      res.status(404).json({ error: "User not found" });
      return;
    }

    const friends = [
      ...user.sentFriendRequests.map((request) => request.receiver),
      ...user.receivedFriendRequests.map((request) => request.sender),
    ];

    const isOwnProfile = currentUserId === user.id;

    const existingRequest = isOwnProfile
      ? null
      : await prisma.friendRequest.findFirst({
          where: {
            OR: [
              { senderId: currentUserId, receiverId: user.id },
              { senderId: user.id, receiverId: currentUserId },
            ],
          },
          select: {
            senderId: true,
            receiverId: true,
            status: true,
          },
        });

    const relationship = {
      isOwnProfile,
      areFriends: existingRequest?.status === "ACCEPTED",
      outgoingRequestPending: existingRequest?.status === "PENDING" && existingRequest.senderId === currentUserId,
      incomingRequestPending: existingRequest?.status === "PENDING" && existingRequest.receiverId === currentUserId,
    };

    res.json({
      id: user.id,
      username: user.username,
      displayName: user.displayName,
      avatarUrl: user.avatarUrl,
      isOnline: isUserOnline(user.id),
      friends: friends.map((friend) => ({
        ...friend,
        isOnline: isUserOnline(friend.id),
      })),
      relationship,
    });
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to get user profile" });
  }
});

router.get("/users/:username", requireAccount, async (req: AuthenticatedRequest, res) => {
  try {
    const user = await prisma.user.findFirst({
      where: { username: req.params.username, isGuest: false },
      select: {
        id: true,
        username: true,
        displayName: true,
        avatarUrl: true,
      },
    });

    if (!user) {
      res.status(404).json({ error: "User not found" });
      return;
    }

    res.json(user);
  } catch (error) {
    console.error(error);

    res.status(500).json({ error: "Failed to find user" });
  }
});

router.patch("/users/me", requireAccount, async (req: AuthenticatedRequest, res) => {
  try {
    const currentUserId = req.userId;

    if (!currentUserId) {
      res.status(401).json({ error: "Unauthorized" });
      return;
    }

    const result = updateProfileSchema.safeParse(req.body);

    if (!result.success) {
      res.status(400).json({ error: "Invalid input", details: result.error.issues });
      return;
    }

    const { username, displayName } = result.data;

    if (username === undefined && displayName === undefined) {
      res.status(400).json({ error: "No fields to update" });
      return;
    }

    const currentUser = await prisma.user.findUnique({
      where: { id: currentUserId },
      select: { username: true },
    });

    if (!currentUser) {
      res.status(404).json({ error: "User not found" });
      return;
    }

    if (username !== undefined) {
      const normalizedUsername = username.trim().toLowerCase();
      if (normalizedUsername !== currentUser.username) {
        const existing = await prisma.user.findUnique({
          where: { username: normalizedUsername },
          select: { id: true },
        });

        if (existing) {
          res.status(409).json({ error: "Username already taken" });
          return;
        }
      }
    }

    const data: { username?: string; displayName?: string | null } = {};

    if (username !== undefined) {
      data.username = username.trim().toLowerCase();
    }

    if (displayName !== undefined) {
      const trimmed = displayName === null ? null : displayName.trim();
      data.displayName = trimmed === "" ? null : trimmed;
    }

    const updated = await prisma.user.update({
      where: { id: currentUserId },
      data,
      select: {
        id: true,
        username: true,
        displayName: true,
        avatarUrl: true,
      },
    });

    res.json(updated);
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to update profile" });
  }
});

router.delete("/users/me", requireAccount, async (req: AuthenticatedRequest, res) => {
  try {
    const currentUserId = req.userId;

    if (!currentUserId) {
      res.status(401).json({ error: "Unauthorized" });
      return;
    }

    const result = deleteAccountSchema.safeParse(req.body);

    if (!result.success) {
      res.status(400).json({ error: "Invalid input", details: result.error.issues });
      return;
    }

    const { username, password } = result.data;

    const user = await prisma.user.findUnique({
      where: { id: currentUserId },
      select: {
        id: true,
        username: true,
        avatarUrl: true,
        passwordHash: true,
      },
    });

    if (!user) {
      res.status(404).json({ error: "User not found" });
      return;
    }

    if (username.trim().toLowerCase() !== user.username) {
      res.status(400).json({ error: "Username does not match" });
      return;
    }

    if (user.passwordHash) {
      if (!password) {
        res.status(400).json({ error: "Password is required" });
        return;
      }

      const matches = await bcrypt.compare(password, user.passwordHash);

      if (!matches) {
        res.status(401).json({ error: "Invalid password" });
        return;
      }
    }

    await forceDisconnectUser(user.id);

    await prisma.$transaction(async (tx) => {
      await tx.message.deleteMany({
        where: {
          OR: [{ senderId: user.id }, { receiverId: user.id }],
        },
      });

      await tx.refreshToken.deleteMany({
        where: { userId: user.id },
      });

      await tx.loginChallenge.deleteMany({
        where: { userId: user.id },
      });

      await tx.friendRequest.deleteMany({
        where: {
          OR: [{ senderId: user.id }, { receiverId: user.id }],
        },
      });

      await tx.user.delete({
        where: { id: user.id },
      });
    });

    await deleteLocalAvatar(user.avatarUrl);

    res.clearCookie("refreshToken");
    res.sendStatus(204);
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to delete account" });
  }
});

export default router;
