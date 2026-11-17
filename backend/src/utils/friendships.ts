import type { Prisma } from "@prisma/client";

// Public user fields used everywhere a friend/requester is returned.
export const friendUserSelect = {
  id: true,
  username: true,
  displayName: true,
  avatarUrl: true,
} satisfies Prisma.UserSelect;

// Valid friendship states.
type FriendshipStatus = "PENDING" | "ACCEPTED" | "DECLINED";

// Match the single friendship row between two users, regardless of who sent
// the request. Pass a status to narrow it to pending/accepted/declined.
export function friendshipWhere(
  userA: string,
  userB: string,
  status?: FriendshipStatus
): Prisma.FriendRequestWhereInput {
  return {
    status,
    OR: [
      { senderId: userA, receiverId: userB },
      { senderId: userB, receiverId: userA },
    ],
  };
}
