import { io, Socket } from "socket.io-client";
import { API_URL } from "./api/client";

export function createSocket(accessToken: string): Socket {
  return io(API_URL || undefined, {
    auth: { token: accessToken },
    withCredentials: true,
  });
}
