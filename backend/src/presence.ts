const userSockets = new Map<string, Set<string>>();

export function addUserSocket(userId: string, socketId: string) {
  let sockets = userSockets.get(userId);

  if (!sockets) {
    sockets = new Set<string>();
    userSockets.set(userId, sockets);
  }

  sockets.add(socketId);
}

export function removeUserSocket(userId: string, socketId: string) {
  const sockets = userSockets.get(userId);

  if (!sockets) return;

  sockets.delete(socketId);

  if (sockets.size === 0) {
    userSockets.delete(userId);
  }
}

export function isUserOnline(userId: string): boolean {
  return (userSockets.get(userId)?.size ?? 0) > 0;
}

export function getOnlineUserCount(): number {
  return userSockets.size;
}
