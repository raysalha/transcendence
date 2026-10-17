import { BrowserRouter, Routes, Route, Link } from "react-router-dom";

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

function App() {
    return (
        <>
            <BrowserRouter>
                <nav>
                    <Link to="/">Home</Link>
                    <Link to="/login">Login</Link>
                    <Link to="/register">Register</Link>
                    <Link to="/settings">Settings</Link>
                    <Link to="/chat">Chat</Link>
                    <Link to="/friends">Friends</Link>
                </nav>

                <Routes>
                    <Route path="/" element={<Home />} />
                    <Route path="/login" element={<Login />} />
                    <Route path="/login/2fa" element={<Login2FA />} />
                    <Route path="/register" element={<Register />} />
                    <Route path="/settings" element={<Settings />} />
                    <Route path="/settings/2fa" element={<Setup2FA />} />
                    <Route path="/settings/password" element={<ChangePassword />} />
                    <Route path="/settings/sessions" element={<Sessions />} />
                    <Route path="/oauth/success" element={<OAuthSuccess />} />
                    <Route path="/chat" element={<Chat />} />
                    <Route path="/friends" element={<Friends />} />
                </Routes>
            </BrowserRouter>
        </>
    );
}

export default App;
