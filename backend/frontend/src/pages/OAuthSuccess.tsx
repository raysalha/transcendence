import { useEffect } from "react";
import { useNavigate } from "react-router-dom";
import { refresh } from "../api/auth";
import { useAuth } from "../auth/AuthContext";

export default function OAuthSuccess() {
    const navigate = useNavigate();
    const { login } = useAuth();

    useEffect(() => {
        refresh()
            .then((result) => {
                if (!result) {
                    navigate("/login");
                    return;
                }

                login(result.accessToken, result.sessionId, result.user);

                localStorage.setItem("hasSession", "true");

                navigate("/");
            })
            .catch(() => {
                navigate("/login");
            });
    }, [login, navigate]);

    return <p>Signing you in...</p>;
}

