import { BrowserRouter, Routes, Route } from "react-router-dom";

import AppShell from "./components/AppShell";
import RequireAuth from "./components/RequireAuth";
import Register from "./pages/Register";
import Login from "./pages/Login";
import Home from "./pages/Home";
import Sessions from "./pages/Sessions";
import OAuthSuccess from "./pages/OAuthSuccess";
import ChangePassword from "./pages/ChangePassword";
import Settings from "./pages/Settings";
import Setup2FA from "./pages/2FASetup";
import Login2FA from "./pages/Login2FA";
import Chat from "./pages/Chat";
import Friends from "./pages/Friends";
import Profile from "./pages/Profile";
import Leaderboard from "./pages/Leaderboard";
import Game from "./pages/Game";
import NotFound from "./pages/NotFound";

function App() {
  return (
    <BrowserRouter>
      <AppShell>
        <Routes>
          <Route path="/" element={<Home />} />
          <Route path="/game" element={<Game />} />
          <Route path="/leaderboards" element={<Leaderboard />} />
          <Route path="/login" element={<Login />} />
          <Route path="/login/2fa" element={<Login2FA />} />
          <Route path="/register" element={<Register />} />
          <Route path="/settings" element={<RequireAuth><Settings /></RequireAuth>} />
          <Route path="/settings/2fa" element={<RequireAuth><Setup2FA /></RequireAuth>} />
          <Route path="/settings/password" element={<RequireAuth><ChangePassword /></RequireAuth>} />
          <Route path="/settings/sessions" element={<RequireAuth><Sessions /></RequireAuth>} />
          <Route path="/oauth/success" element={<OAuthSuccess />} />
          <Route path="/chat" element={<Chat />} />
          <Route path="/friends" element={<Friends />} />
          <Route path="/profile" element={<Profile />} />
          <Route path="/profile/:username" element={<Profile />} />
          <Route path="*" element={<NotFound />} />
        </Routes>
      </AppShell>
    </BrowserRouter>
  );
}

export default App;
