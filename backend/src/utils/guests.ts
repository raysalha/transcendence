import { prisma } from "../prisma.js";

// Guest accounts are temporary. This removes one completely, including related
// rows. Message relations have no ON DELETE CASCADE, so they are removed first.
export async function deleteGuestUser(userId: string): Promise<boolean> {
  const user = await prisma.user.findUnique({
    where: { id: userId },
    select: { isGuest: true },
  });

  if (!user?.isGuest) return false;

  await prisma.$transaction([
    prisma.message.deleteMany({
      where: {
        OR: [{ senderId: userId }, { receiverId: userId }],
      },
    }),
    prisma.user.delete({ where: { id: userId } }),
  ]);

  return true;
}

// Guests whose refresh sessions have all expired are effectively gone. Run on
// startup and periodically so simply closing the tab does not leave rows behind.
export async function cleanupExpiredGuestUsers(): Promise<number> {
  const staleGuests = await prisma.user.findMany({
    where: {
      isGuest: true,
      refreshTokens: {
        every: { expiresAt: { lt: new Date() } },
      },
    },
    select: { id: true },
  });

  let deleted = 0;
  for (const guest of staleGuests) {
    if (await deleteGuestUser(guest.id)) deleted++;
  }

  return deleted;
}
