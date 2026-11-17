import { disconnectGameUser } from "../game/game-proxy.js";
import { socketServer } from "../socket.js";

// Disconnect a user's Socket.IO and game connections.
export function forceDisconnectUser(userId: string) {
  try {
    socketServer?.in(`user:${userId}`).disconnectSockets(true);
  } catch (error) {
    console.error("Failed to disconnect Socket.IO user:", error);
  }

  try {
    disconnectGameUser(userId);
  } catch (error) {
    console.error("Failed to disconnect game user:", error);
  }
}
