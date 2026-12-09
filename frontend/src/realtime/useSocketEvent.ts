import { useEffect, useRef } from "react";
import { useAuth } from "../auth/AuthContext";

// Subscribe to a Socket.IO event while keeping the latest handler without
// re-registering the listener on every render.
export function useSocketEvent<T = unknown>(event: string, handler: (payload: T) => void): void {
  const { socket } = useAuth();
  const handlerRef = useRef(handler);

  useEffect(() => {
    handlerRef.current = handler;
  }, [handler]);

  useEffect(() => {
    if (!socket) return;

    const listener = (payload: T) => handlerRef.current(payload);

    socket.on(event, listener);

    return () => {
      socket.off(event, listener);
    };
  }, [socket, event]);
}

// Run a refresh function when the shared socket reconnects. The first connect
// after mount is skipped because the page already loaded its initial data.
export function useSocketReconnect(handler: () => void): void {
  const { socket } = useAuth();
  const handlerRef = useRef(handler);

  useEffect(() => {
    handlerRef.current = handler;
  }, [handler]);

  useEffect(() => {
    if (!socket) return;

    let hasConnected = socket.connected;

    const listener = () => {
      if (hasConnected) handlerRef.current();
      hasConnected = true;
    };

    socket.on("connect", listener);

    return () => {
      socket.off("connect", listener);
    };
  }, [socket]);
}
