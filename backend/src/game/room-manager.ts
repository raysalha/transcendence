import { randomBytes } from "node:crypto";
import { GameRoom } from "./room.js";

export class RoomManager {
  private rooms = new Map<string, GameRoom>();

  createRoom(hostUserId: string): GameRoom {
    let roomId: string;

    do {
      roomId = randomBytes(3).toString("hex").toUpperCase();
    } while (this.rooms.has(roomId));

    const room = new GameRoom(roomId);
    room.setHost(hostUserId);

    this.rooms.set(roomId, room);

    return room;
  }

  getRoom(roomId: string): GameRoom | undefined {
    return this.rooms.get(roomId);
  }

  getRooms(): GameRoom[] {
    return Array.from(this.rooms.values());
  }

  deleteRoom(roomId: string): void {
    this.rooms.delete(roomId);
  }

  removePlayerFromRooms(userId: string): void {
    for (const [roomId, room] of this.rooms) {
      if (!room.hasPlayer(userId)) {
        continue;
      }

      room.removePlayer(userId);

      if (room.getPlayerCount() === 0) {
        this.rooms.delete(roomId);
      } else {
        room.broadcast({
          type: "room_state",
          roomId,
          players: room.getPlayers(),
          hostUserId: room.hostUserId,
        });
      }

      return;
    }
  }
}
