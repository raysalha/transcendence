import { Router } from "express";
import { prisma } from "../prisma.js";
import { requireAuth, type AuthenticatedRequest } from "../middleware/auth.js";
import { isUserOnline } from "../presence.js";

const router = Router();

router.get(
  "/users/me/profile",
  requireAuth,
  async (req: AuthenticatedRequest, res) => {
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
          sentFriendRequests: {
            where: { status: "ACCEPTED" },
            select: {
              receiver: {
                select: {
                  id: true,
                  username: true,
                  displayName: true,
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
        isOnline: isUserOnline(user.id),
        friends: friends.map((friend) => ({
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
  },
);

router.get(
  "/users/:username/profile",
  requireAuth,
  async (req: AuthenticatedRequest, res) => {
    try {
      const currentUserId = req.userId;
      const username = req.params.username;

      if (!currentUserId) {
        res.status(401).json({ error: "Unauthorized" });
        return;
      }

      const user = await prisma.user.findUnique({
        where: { username },
        select: {
          id: true,
          username: true,
          displayName: true,
          sentFriendRequests: {
            where: { status: "ACCEPTED" },
            select: {
              receiver: {
                select: {
                  id: true,
                  username: true,
                  displayName: true,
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
        outgoingRequestPending:
          existingRequest?.status === "PENDING" &&
          existingRequest.senderId === currentUserId,
        incomingRequestPending:
          existingRequest?.status === "PENDING" &&
          existingRequest.receiverId === currentUserId,
      };

      res.json({
        id: user.id,
        username: user.username,
        displayName: user.displayName,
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
  },
);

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
  },
);

export default router;
