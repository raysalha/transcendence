import { useEffect, useState } from "react";
import { useAuth } from "../auth/AuthContext";
import { refresh } from "../api/auth";
import { apiFetch } from "../api/client";
import Alert from "../components/ui/Alert";
import { ButtonLink } from "../components/ui/Button";
import { Card } from "../components/ui/Card";
import { PageContainer } from "../components/ui/Page";
import { EmptyState, LoadingState } from "../components/ui/States";

declare global {
  interface Window {
    __GAME_ACCESS_TOKEN?: string;
    __GAME_SERVER_URL?: string;
    __GAME_PLAYER_NAME?: string;
    __GAME_DISPLAY_NAME?: string;
    __GAME_USERNAME?: string;
    __GAME_IS_GUEST?: boolean;
  }
}

function isWebGLSupported(): boolean {
  try {
    const canvas = document.createElement("canvas");
    return Boolean(
      window.WebGLRenderingContext &&
        (canvas.getContext("webgl2") ||
          canvas.getContext("webgl") ||
          canvas.getContext("experimental-webgl")),
    );
  } catch {
    return false;
  }
}

export default function Game() {
  const auth = useAuth();
  const [ready, setReady] = useState(false);
  const [sessionError, setSessionError] = useState(false);
  const [webglSupported] = useState(isWebGLSupported);

  useEffect(() => {
    if (auth.loading) return;
    if (!auth.accessToken) {
      setReady(true);
      return;
    }

    let active = true;
    refresh()
      .then(async (session) => {
        if (!active) return;
        if (!session) {
          setSessionError(true);
          return;
        }
        auth.login(session.accessToken, session.sessionId, session.user);
        try {
          const profile = await apiFetch("/users/me/profile", {
            headers: { Authorization: `Bearer ${session.accessToken}` },
          });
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

  const accessToken = auth.accessToken;

  useEffect(() => {
    if (!accessToken) return;

    // The Godot export is served from this origin and reads the token from its
    // parent window. It is never included in the iframe URL or persisted.
    window.__GAME_ACCESS_TOKEN = accessToken;
    window.__GAME_IS_GUEST = auth.user?.isGuest === true;
    const configuredUrl = import.meta.env.VITE_GAME_SERVER_URL;
    window.__GAME_SERVER_URL =
      configuredUrl ||
      `${window.location.protocol === "https:" ? "wss:" : "ws:"}//${window.location.hostname}:3000`;

    return () => {
      delete window.__GAME_ACCESS_TOKEN;
      delete window.__GAME_SERVER_URL;
      delete window.__GAME_PLAYER_NAME;
      delete window.__GAME_DISPLAY_NAME;
      delete window.__GAME_USERNAME;
      delete window.__GAME_IS_GUEST;
    };
  }, [accessToken, auth.user?.isGuest]);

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

  if (!ready) {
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
            Enable hardware acceleration/WebGL in your browser settings, update your graphics drivers, or try a
            modern browser such as Chrome, Firefox, Edge, or Safari.
          </Alert>

          <ButtonLink to="/" variant="secondary" className="mt-6 inline-flex">
            Return home
          </ButtonLink>
        </Card>
      </PageContainer>
    );
  }

  return (
    <div className="h-[calc(100dvh-4rem)] w-full bg-black">
      <iframe
        title="Online board game"
        src="/godot/index.html"
        className="h-full w-full border-0"
        allow="fullscreen; gamepad"
      />
    </div>
  );
}
