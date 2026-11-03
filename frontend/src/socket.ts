import { io, Socket } from "socket.io-client";

const SOCKET_URL = import.meta.env.VITE_BACKEND_URL;

export function createSocket(accessToken: string): Socket {
  return io(SOCKET_URL, {
    auth: {
      token: accessToken,
    },
    withCredentials: true,
  });
}
