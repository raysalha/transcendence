import { useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { useAuth } from "../auth/AuthContext";
import { refresh } from "../api/auth";

declare global {
  interface Window {
    __GAME_ACCESS_TOKEN?: string;
    __GAME_SERVER_URL?: string;
  }
}

export default function Game() {
  const auth = useAuth();
  const [ready, setReady] = useState(false);
  const [sessionError, setSessionError] = useState(false);

  useEffect(() => {
    if (auth.loading) return;
    if (!auth.accessToken) {
      setReady(true);
      return;
    }

    let active = true;
    refresh()
      .then((session) => {
        if (!active) return;
        if (!session) {
          setSessionError(true);
          return;
        }
        auth.login(session.accessToken, session.sessionId, session.user);
        setReady(true);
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
    };
  }, [accessToken]);

  if (sessionError) return <p>Your session could not be refreshed. Please sign in again.</p>;
  if (!ready) return <p>Preparing your game session…</p>;
  if (!accessToken) {
    return <p><Link to="/login">Sign in</Link> to play online.</p>;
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
