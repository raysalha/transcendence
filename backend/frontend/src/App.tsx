import { BrowserRouter, Routes, Route, Link } from "react-router-dom";

import Register from "./pages/Register";
import Login from "./pages/Login";
import Home from "./pages/Home";
import Settings from "./pages/Settings";
import OAuthSuccess from "./pages/OAuthSuccess";
import Login2FA from "./pages/Login2FA";

function App() {
    return (
        <>
            <BrowserRouter>
                <nav>
                    <Link to="/">Home</Link>
                    <Link to="/login">Login</Link>
                    <Link to="/register">Register</Link>
                    <Link to="/settings">Settings</Link>
                </nav>

                <Routes>
                    <Route path="/" element={<Home />} />
                    <Route path="/login" element={<Login />} />
                    <Route path="/login/2fa" element={<Login2FA />} />
                    <Route path="/register" element={<Register />} />
                    <Route path="/settings" element={<Settings />} />
                    <Route path="/oauth/success" element={<OAuthSuccess />} />
                </Routes>
            </BrowserRouter>
        </>
    );
}

export default App;
