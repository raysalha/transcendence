import React from "react";
import ReactDOM from "react-dom/client";
import App from "./App.tsx";
import "./index.css";
import { AuthProvider } from "./auth/AuthContext";

// Remove Godot's old cache; Google Chrome doesn't update the game for some reason.
if ("serviceWorker" in navigator) {
  void navigator.serviceWorker
    .getRegistrations()
    .then((registrations) => Promise.all(registrations.map((registration) => registration.unregister())))
    .catch(() => {});
  if ("caches" in window) {
    void caches
      .keys()
      .then((keys) => Promise.all(keys.filter((key) => key.includes("-sw-cache-")).map((key) => caches.delete(key))))
      .catch(() => {});
  }
}

ReactDOM.createRoot(document.getElementById("root")!).render(
  <React.StrictMode>
    <AuthProvider>
      <App />
    </AuthProvider>
  </React.StrictMode>
);
