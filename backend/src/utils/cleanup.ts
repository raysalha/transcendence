import { disconnectGameSession, disconnectGameUser } from "../game/game-proxy.js";
import { disconnectSessionSockets, socketServer } from "../socket.js";

// Disconnect every live Socket.IO and game connection for one session.
export function forceDisconnectSession(sessionId: string) {
  try {
    disconnectSessionSockets(sessionId);
  } catch (error) {
    console.error("Failed to disconnect Socket.IO session:", error);
  }

  try {
    disconnectGameSession(sessionId);
  } catch (error) {
    console.error("Failed to disconnect game session:", error);
  }
}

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
