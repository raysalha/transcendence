import type { Server as HttpServer } from "node:http";
import type { Server as SocketIOServer } from "socket.io";
import type { WebSocketServer } from "ws";
import { RoomManager } from "../game/room-manager.js";

let io: SocketIOServer | null = null;
let wss: WebSocketServer | null = null;
let roomManager: RoomManager | null = null;

export function registerCleanup({
  ioServer,
  wsServer,
  rooms,
}: {
  ioServer: SocketIOServer;
  wsServer: WebSocketServer;
  rooms: RoomManager;
}) {
  io = ioServer;
  wss = wsServer;
  roomManager = rooms;
}

export function forceDisconnectUser(userId: string) {
  if (roomManager) {
    try {
      roomManager.removePlayerFromRooms(userId);
    } catch (error) {
      console.error("Failed to remove user from rooms:", error);
    }
  }

  if (io) {
    try {
      for (const socket of io.sockets.sockets.values()) {
        if (socket.data?.userId === userId) {
          socket.disconnect(true);
        }
      }
    } catch (error) {
      console.error("Failed to disconnect socket.io user:", error);
    }
  }

  if (wss) {
    try {
      for (const client of wss.clients) {
        // @ts-expect-error - custom property
        if (client.userId === userId) {
          try {
            client.close(1000, "Account deleted");
          } catch {
            // ignore
          }
        }
      }
    } catch (error) {
      console.error("Failed to close game websocket user:", error);
    }
  }
}
