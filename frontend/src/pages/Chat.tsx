import { useEffect, useState } from "react";
import { useAuth } from "../auth/AuthContext";
import { createSocket } from "../socket";
import type { Socket } from "socket.io-client";

interface Message {
    id: number;
    content: string;
    senderId: string;
    receiverId: string;
    createdAt: string;
}

interface UserResult {
    id: string;
    username: string;
    displayName: string | null;
}

export default function Chat() {
    const { accessToken, user } = useAuth();

    const [otherUserId, setOtherUserId] = useState("");
    const [username, setUsername] = useState("");
    const [messageText, setMessageText] = useState("");
    const [messages, setMessages] = useState<Message[]>([]);
    const [socket, setSocket] = useState<Socket | null>(null);

    const [loading, setLoading] = useState(false);
    const [error, setError] = useState("");

    useEffect(() => {
        if (!accessToken) {
            return;
        }

        const newSocket = createSocket(accessToken);

        newSocket.on("connect", () => {
            console.log("Socket connected:", newSocket.id);
        });

        newSocket.on("connect_error", (error) => {
            console.error("Socket connection error:", error.message);
        });

        newSocket.on("new_message", (message: Message) => {
            setMessages((previous) => [...previous, message]);
        });

        setSocket(newSocket);

        return () => {
            newSocket.disconnect();
        };
    }, [accessToken]);

    async function loadChat() {
        if (!accessToken || !username.trim()) {
            return;
        }

        setLoading(true);
        setError("");
        setMessages([]);
        setOtherUserId("");

        try {
            // Find the user by username
            const userResponse = await fetch(
                `http://localhost:3000/users/${encodeURIComponent(username.trim())}`,
                {
                    headers: {
                        Authorization: `Bearer ${accessToken}`,
                    },
                }
            );

            if (!userResponse.ok) {
                const data = await userResponse.json();
                throw new Error(data.error ?? "User not found");
            }

            const otherUser: UserResult = await userResponse.json();

            // Store their UUID internally
            setOtherUserId(otherUser.id);

            // Get conversation history
            const messagesResponse = await fetch(
                `http://localhost:3000/messages/${otherUser.id}`,
                {
                    headers: {
                        Authorization: `Bearer ${accessToken}`,
                    },
                }
            );

            if (!messagesResponse.ok) {
                const data = await messagesResponse.json();
                throw new Error(
                    data.error ?? "Failed to load messages"
                );
            }

            const data: Message[] = await messagesResponse.json();

            setMessages(data);
        } catch (error) {
            setError(
                error instanceof Error
                    ? error.message
                    : "Something went wrong"
            );
        } finally {
            setLoading(false);
        }
    }

    function sendMessage() {
        if (!socket || !otherUserId || !messageText.trim()) {
            return;
        }

        socket.emit("send_message", {
            receiverId: otherUserId,
            content: messageText,
        });

        setMessageText("");
    }

    return (
        <div className="min-h-screen bg-slate-950 text-white p-8">
            <div className="mx-auto max-w-4xl h-[80vh] rounded-2xl border border-slate-800 bg-slate-900 overflow-hidden flex flex-col">

                {/* Header */}
                <div className="border-b border-slate-800 px-6 py-4">
                    <h1 className="text-lg font-semibold">
                        Chat
                    </h1>

                    <p className="text-sm text-slate-400">
                        Logged in as: {user?.email}
                    </p>
                </div>

                {/* Select user */}
                <div className="border-b border-slate-800 p-4">
                    <div className="flex gap-3">
                        <input
                            type="text"
                            value={username}
                            onChange={(event) =>
                                setUsername(event.target.value)
                            }
                            onKeyDown={(event) => {
                                if (event.key === "Enter") {
                                    loadChat();
                                }
                            }}
                            placeholder="Enter username"
                            className="flex-1 rounded-lg border border-slate-700 bg-slate-800 px-4 py-3 text-sm outline-none focus:border-blue-500"
                        />

                        <button
                            type="button"
                            onClick={loadChat}
                            disabled={loading || !username.trim()}
                            className="rounded-lg bg-blue-600 px-5 py-3 text-sm font-semibold hover:bg-blue-500 disabled:opacity-50"
                        >
                            {loading ? "Loading..." : "Load Chat"}
                        </button>
                    </div>

                    {error && (
                        <p className="mt-2 text-sm text-red-400">
                            {error}
                        </p>
                    )}
                </div>

                {/* Messages */}
                <div className="flex-1 overflow-y-auto p-6 space-y-3">
                    {messages.length === 0 ? (
                        <div className="flex items-center justify-center h-full text-slate-500">
                            No messages yet
                        </div>
                    ) : (
                        messages.map((message) => {
                            const isMine =
                                message.senderId === user?.id;

                            return (
                                <div
                                    key={message.id}
                                    className={`flex ${
                                        isMine
                                            ? "justify-end"
                                            : "justify-start"
                                    }`}
                                >
                                    <div
                                        className={`max-w-[70%] rounded-2xl px-4 py-3 ${
                                            isMine
                                                ? "bg-blue-600"
                                                : "bg-slate-800"
                                        }`}
                                    >
                                        <p>{message.content}</p>

                                        <p className="mt-1 text-xs opacity-60">
                                            {new Date(
                                                message.createdAt
                                            ).toLocaleTimeString()}
                                        </p>
                                    </div>
                                </div>
                            );
                        })
                    )}
                </div>

                {/* Message input */}
                <div className="border-t border-slate-800 p-4">
                    <div className="flex gap-3">
                        <input
                            type="text"
                            value={messageText}
                            onChange={(event) =>
                                setMessageText(event.target.value)
                            }
                            onKeyDown={(event) => {
                                if (event.key === "Enter") {
                                    sendMessage();
                                }
                            }}
                            placeholder="Type a message..."
                            disabled={!otherUserId}
                            className="flex-1 rounded-lg border border-slate-700 bg-slate-800 px-4 py-3 text-sm outline-none focus:border-blue-500 disabled:opacity-50"
                        />

                        <button
                            type="button"
                            onClick={sendMessage}
                            disabled={
                                !otherUserId ||
                                !messageText.trim() ||
                                !socket
                            }
                            className="rounded-lg bg-blue-600 px-6 py-3 text-sm font-semibold hover:bg-blue-500 disabled:opacity-50"
                        >
                            Send
                        </button>
                    </div>
                </div>

            </div>
        </div>
    );
}

