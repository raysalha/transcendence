import { logout } from "../api/auth";
import { useAuth } from "../auth/AuthContext";
import { useNavigate } from "react-router-dom";

export default function Home() {
    const auth = useAuth();
    const navigate = useNavigate();
    const isLoggedin = localStorage.getItem("hasSession");

    async function handleLogout() {
        try {
            await logout();
            auth.logout();
            navigate("/");
        } catch (error) {
            console.error(error.message);
        }
    }

    return (
        <>
            <div>
                {isLoggedin ? (
                    <button
                        onClick={handleLogout}
                        type="submit"
                        className="w-full rounded-lg bg-blue-600 px-4 py-3 text-sm font-semibold text-white shadow-lg shadow-blue-600/20 transition hover:bg-blue-500 focus:outline-none focus:ring-2 focus:ring-blue-500 focus:ring-offset-2 focus:ring-offset-slate-900 active:scale-[0.99]"
                    >
                        Logout
                    </button>
                ) : (
                    "Sign in"
                )}
            </div>
        </>
    );
}

