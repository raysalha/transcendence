import { useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { useAuth } from "../auth/AuthContext";
import { refresh } from "../api/auth";
import { apiFetch } from "../api/client";

declare global {
  interface Window {
    __GAME_ACCESS_TOKEN?: string;
    __GAME_SERVER_URL?: string;
    __GAME_PLAYER_NAME?: string;
    __GAME_DISPLAY_NAME?: string;
    __GAME_USERNAME?: string;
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
    return () => { active = false; };
  }, [auth.loading]);

  const accessToken = auth.accessToken;

  useEffect(() => {
    if (!accessToken) return;

    // The Godot export is served from this origin and reads the token from its
    // parent window. It is never included in the iframe URL or persisted.
    window.__GAME_ACCESS_TOKEN = accessToken;
    const configuredUrl = import.meta.env.VITE_GAME_SERVER_URL;
    window.__GAME_SERVER_URL = configuredUrl ||
      `${window.location.protocol === "https:" ? "wss:" : "ws:"}//${window.location.hostname}:3000`;

    return () => {
      delete window.__GAME_ACCESS_TOKEN;
      delete window.__GAME_SERVER_URL;
      delete window.__GAME_PLAYER_NAME;
      delete window.__GAME_DISPLAY_NAME;
      delete window.__GAME_USERNAME;
    };
  }, [accessToken]);

  if (sessionError) return <p>Your session could not be refreshed. Please sign in again.</p>;
  if (!ready) return <p>Preparing your game session…</p>;
  if (!accessToken) {
    return <p><Link to="/login">Sign in</Link> to play online.</p>;
  }
  if (!webglSupported) {
    return (
      <main className="mx-auto max-w-2xl p-6">
        <h1 className="mb-3 text-2xl font-bold">WebGL Required</h1>
        <p className="mb-2">
          Your browser does not support WebGL, or WebGL is disabled. This game needs WebGL to run.
        </p>
        <p className="mb-2">
          Enable hardware acceleration/WebGL in your browser settings, update your graphics drivers,
          or try a modern browser such as Chrome, Firefox, Edge, or Safari.
        </p>
        <p>
          <Link to="/">Return home</Link>
        </p>
      </main>
    );
  }

  return (
    <main className="h-[calc(100vh-4rem)] w-full">
      <iframe
        title="Online board game"
        src="/godot/index.html"
        className="h-full w-full border-0"
        allow="autoplay; fullscreen; gamepad"
        allowFullScreen
      />
    </main>
  );
}
