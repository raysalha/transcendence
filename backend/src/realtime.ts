import type { Server } from "socket.io";

// Socket.IO server instance, registered by createSocketServer. Keeping it in a
// small module lets HTTP routes and utility code emit events without importing
// the socket server (which imports session utilities) and creating a cycle.
let io: Server | null = null;

export function userRoom(userId: string): string {
  return `user:${userId}`;
}

export function setRealtimeServer(server: Server | null): void {
  io = server;
}

export function emitToUser(userId: string, event: string, payload: unknown): void {
  io?.to(userRoom(userId)).emit(event, payload);
}

export function emitGlobal(event: string, payload: unknown): void {
  io?.emit(event, payload);
}
