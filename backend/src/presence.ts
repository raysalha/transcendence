const userSockets = new Map<string, Set<string>>();

// Add a live socket for a user. Returns true when this is the user's first
// socket, meaning they just transitioned from offline to online.
export function addUserSocket(userId: string, socketId: string): boolean {
  const wasOnline = (userSockets.get(userId)?.size ?? 0) > 0;
  let sockets = userSockets.get(userId);

  if (!sockets) {
    sockets = new Set<string>();
    userSockets.set(userId, sockets);
  }

  sockets.add(socketId);

  return !wasOnline;
}

// Remove a live socket for a user. Returns true when this was their last
// socket, meaning they just transitioned from online to offline.
export function removeUserSocket(userId: string, socketId: string): boolean {
  const sockets = userSockets.get(userId);

  if (!sockets) return false;

  sockets.delete(socketId);

  if (sockets.size === 0) {
    userSockets.delete(userId);
    return true;
  }

  return false;
}

export function isUserOnline(userId: string): boolean {
  return (userSockets.get(userId)?.size ?? 0) > 0;
}

export function getOnlineUserCount(): number {
  return userSockets.size;
}

// Snapshot of every currently online user, used when a socket connects.
export function getOnlineUserIds(): string[] {
  return [...userSockets.keys()];
}
