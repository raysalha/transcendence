import type { Prisma } from "@prisma/client";

// Fields needed to build the user object returned by the auth endpoints.
export const publicUserSelect = {
  id: true,
  email: true,
  username: true,
  displayName: true,
  avatarUrl: true,
  passwordHash: true,
  googleId: true,
  isGuest: true,
  isAdmin: true,
  surveyCompleted: true,
} satisfies Prisma.UserSelect;

// Database shape used to build the public user response.
type PublicUserRecord = Prisma.UserGetPayload<{ select: typeof publicUserSelect }>;

// Shape a database user for API responses without leaking credentials.
export function toPublicUser(user: PublicUserRecord) {
  return {
    id: user.id,
    email: user.email,
    username: user.username,
    displayName: user.displayName,
    avatarUrl: user.avatarUrl,
    hasPassword: user.passwordHash !== null,
    hasGoogle: user.googleId !== null,
    isGuest: user.isGuest,
    isAdmin: user.isAdmin,
    surveyCompleted: user.surveyCompleted,
  };
}
