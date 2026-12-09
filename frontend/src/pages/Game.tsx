import { useCallback, useEffect, useRef, useState } from "react";
import { useSearchParams } from "react-router-dom";
import { useAuth } from "../auth/AuthContext";
import { API_URL } from "../api/client";
import { getFriends, getMyProfile, type PublicUser } from "../api/users";
import { useSocketEvent, useSocketReconnect } from "../realtime/useSocketEvent";
import type {
  FriendRemovedEvent,
  FriendRequestEvent,
  ProfileUpdatedEvent,
  UserDeletedEvent,
} from "../realtime/types";
import Alert from "../components/ui/Alert";
import { ButtonLink } from "../components/ui/Button";
import { Card } from "../components/ui/Card";
import { PageContainer } from "../components/ui/Page";
import { EmptyState, LoadingState } from "../components/ui/States";

type GameInviteResult = {
  ok: boolean;
  message: string;
};

declare global {
  interface Window {
    __GAME_ACCESS_TOKEN?: string;
    __GAME_SERVER_URL?: string;
    __GAME_PLAYER_NAME?: string;
    __GAME_DISPLAY_NAME?: string;
    __GAME_USERNAME?: string;
    __GAME_IS_GUEST?: boolean;
    __GAME_JOIN_ROOM?: string;
    __GAME_FRIENDS?: Array<Pick<PublicUser, "id" | "username" | "displayName">>;
    __GAME_SEND_INVITE?: (username: string, roomId: string) => GameInviteResult;
  }
}

function isWebGLSupported(): boolean {
  try {
    const canvas = document.createElement("canvas");
    return Boolean(
      window.WebGLRenderingContext &&
      (canvas.getContext("webgl2") || canvas.getContext("webgl") || canvas.getContext("experimental-webgl")),
    );
  } catch {
    return false;
  }
}

export default function Game() {
  const auth = useAuth();
  const [searchParams] = useSearchParams();
  const [ready, setReady] = useState(false);
  const [bridgeReady, setBridgeReady] = useState(false);
  const [sessionError, setSessionError] = useState(false);
  const [webglSupported] = useState(isWebGLSupported);
  const friendsRef = useRef<PublicUser[]>([]);
  const friendsRequestRef = useRef(0);
  const socketRef = useRef(auth.socket);
  const accessTokenRef = useRef(auth.accessToken);
  const joinRoom = (searchParams.get("join") || "").trim().toUpperCase();
  const accessToken = auth.accessToken;

  // Reload the friend list used by the embedded Godot lobby.
  const loadFriends = useCallback(async () => {
    const requestId = ++friendsRequestRef.current;
    const token = accessTokenRef.current;

    if (!token || auth.user?.isGuest === true) {
      friendsRef.current = [];
      window.__GAME_FRIENDS = [];
      return;
    }

    try {
      const friends = await getFriends(token);
      if (requestId !== friendsRequestRef.current) return;
      friendsRef.current = friends;
      window.__GAME_FRIENDS = friends.map(({ id, username, displayName }) => ({
        id,
        username,
        displayName,
      }));
    } catch {
      if (requestId !== friendsRequestRef.current) return;
      friendsRef.current = [];
      window.__GAME_FRIENDS = [];
    }
  }, [auth.user?.isGuest]);

  // Ensure the access token is fresh and pass the player's name to Godot.
  useEffect(() => {
    if (auth.loading) return;
    if (!auth.accessToken) {
      setReady(true);
      return;
    }

    let active = true;
    auth
      .ensureFreshToken()
      .then(async (session) => {
        if (!active) return;
        if (!session) {
          setSessionError(true);
          return;
        }
        try {
          const profile = await getMyProfile(session.accessToken);
          if (!active || !profile) return;
          const displayName = typeof profile.displayName === "string" ? profile.displayName.trim() : "";
          const username = typeof profile.username === "string" ? profile.username.trim() : "";
          const playerName = displayName || username;
          if (displayName) window.__GAME_DISPLAY_NAME = displayName;
          if (username) window.__GAME_USERNAME = username;
          if (playerName) window.__GAME_PLAYER_NAME = playerName;
        } catch {
          // Non-fatal: Godot falls back to a generic player name.
        }
        if (active) setReady(true);
      })
      .catch(() => {
        if (active) setSessionError(true);
      });
    return () => {
      active = false;
    };
  }, [auth.loading]);

  useEffect(() => {
    accessTokenRef.current = accessToken;

    if (!accessToken) {
      delete window.__GAME_ACCESS_TOKEN;
      delete window.__GAME_IS_GUEST;
      return;
    }

    // The Godot export is served from this origin and reads the token from its
    // parent window. It is never included in the iframe URL or persisted.
    // Keep the old value in place until the new one is assigned so a refresh
    // cannot leave Godot with an empty bridge value mid-update.
    window.__GAME_ACCESS_TOKEN = accessToken;
    window.__GAME_IS_GUEST = auth.user?.isGuest === true;
    window.__GAME_SERVER_URL = API_URL.replace(/^http/, "ws");
  }, [accessToken, auth.user?.isGuest]);

  useEffect(() => {
    return () => {
      delete window.__GAME_ACCESS_TOKEN;
      delete window.__GAME_SERVER_URL;
      delete window.__GAME_PLAYER_NAME;
      delete window.__GAME_DISPLAY_NAME;
      delete window.__GAME_USERNAME;
      delete window.__GAME_IS_GUEST;
    };
  }, []);

  // Invite links open /game?join=CODE. Godot reads this bridge value (or the
  // iframe URL below) and joins the room automatically after the socket opens.
  useEffect(() => {
    window.__GAME_JOIN_ROOM = joinRoom;
    return () => {
      delete window.__GAME_JOIN_ROOM;
    };
  }, [joinRoom]);

  useEffect(() => {
    socketRef.current = auth.socket;
  }, [auth.socket]);

  // The embedded lobby reads friends and sends invites through the parent page,
  // which owns the authenticated REST + Socket.IO session.
  useEffect(() => {
    setBridgeReady(false);
    const token = accessTokenRef.current;

    if (!token || auth.user?.isGuest === true) {
      friendsRef.current = [];
      window.__GAME_FRIENDS = [];
      delete window.__GAME_SEND_INVITE;
      setBridgeReady(true);
      return;
    }

    window.__GAME_SEND_INVITE = (username, roomId) => {
      const target = friendsRef.current.find(
        (friend) => friend.username.toLowerCase() === username.trim().toLowerCase(),
      );

      if (!target) return { ok: false, message: `${username} is not in your friends list.` };
      if (!roomId) return { ok: false, message: "The room code is not ready yet." };

      const socket = socketRef.current;
      if (!socket || !socket.connected) {
        return { ok: false, message: "Chat is reconnecting. Try again in a moment." };
      }

      const link = `${window.location.origin}/game?join=${encodeURIComponent(roomId)}`;
      socket.emit("send_message", {
        receiverId: target.id,
        content: `Join my game: ${link}`,
      });
      return { ok: true, message: `Invite sent to ${target.displayName || target.username}.` };
    };

    let active = true;

    void loadFriends().finally(() => {
      if (active) setBridgeReady(true);
    });

    return () => {
      active = false;
      delete window.__GAME_FRIENDS;
      delete window.__GAME_SEND_INVITE;
    };
  }, [auth.user?.id, auth.user?.isGuest, loadFriends]);

  // Keep the Godot lobby's invite list current while it stays open.
  useSocketEvent<FriendRequestEvent>("friend_request:updated", ({ request }) => {
    if (request.status === "ACCEPTED") {
      void loadFriends();
    }
  });

  useSocketEvent<FriendRemovedEvent>("friend:removed", () => {
    void loadFriends();
  });

  useSocketEvent<ProfileUpdatedEvent>("profile:updated", ({ user: updated }) => {
    if (friendsRef.current.some((friend) => friend.id === updated.id)) {
      void loadFriends();
    }
  });

  useSocketEvent<UserDeletedEvent>("user:deleted", ({ userId }) => {
    if (friendsRef.current.some((friend) => friend.id === userId)) {
      void loadFriends();
    }
  });

  useSocketReconnect(() => {
    void loadFriends();
  });

  if (sessionError) {
    return (
      <PageContainer>
        <EmptyState
          icon="!"
          title="Your session could not be refreshed"
          description="Sign in again to get back into the party."
          action={<ButtonLink to="/login">Sign in again</ButtonLink>}
        />
      </PageContainer>
    );
  }

  if (!ready || (accessToken && !bridgeReady)) {
    return (
      <PageContainer className="flex flex-1 items-center">
        <Card className="w-full">
          <LoadingState label="Preparing your game session..." />
        </Card>
      </PageContainer>
    );
  }

  if (!accessToken) {
    return (
      <PageContainer>
        <EmptyState
          icon="🎲"
          title="Sign in to play online"
          description="Create an account or sign in to host and join online rooms."
          action={
            <div className="flex flex-wrap justify-center gap-3">
              <ButtonLink to="/login">Sign in</ButtonLink>
              <ButtonLink to="/register" variant="secondary">
                Create account
              </ButtonLink>
            </div>
          }
        />
      </PageContainer>
    );
  }

  if (!webglSupported) {
    return (
      <PageContainer width="3xl">
        <Card padding="lg">
          <h1 className="font-display text-2xl font-black text-ink">WebGL required</h1>
          <p className="mt-2 text-sm text-ink-muted">
            Your browser does not support WebGL, or WebGL is disabled. This game needs WebGL to run.
          </p>

          <Alert variant="warning" className="mt-5" title="How to fix it">
            Enable hardware acceleration/WebGL in your browser settings, update your graphics drivers, or try a modern
            browser such as Chrome, Firefox, Edge, or Safari.
          </Alert>

          <ButtonLink to="/" variant="secondary" className="mt-6 inline-flex">
            Return home
          </ButtonLink>
        </Card>
      </PageContainer>
    );
  }

  return (
    <div className="relative min-h-0 w-full flex-1 bg-black">
      <iframe
        title="Online board game"
        src={joinRoom ? `/godot/index.html?join=${encodeURIComponent(joinRoom)}` : "/godot/index.html"}
        className="absolute inset-0 h-full w-full border-0"
        allow="fullscreen; gamepad"
      />
      <div className="absolute inset-0 hidden place-content-center bg-canvas p-6 text-center text-lg font-semibold [@media(orientation:portrait)_and_(pointer:coarse)]:grid">
        Rotate your device to play. or use a pc like a real gamer.
      </div>
    </div>
  );
}
