import { useCallback, useEffect, useRef, useState } from "react";
import { useSearchParams } from "react-router-dom";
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
    const [searchParams] = useSearchParams();
    const profileUsername = searchParams.get("username");

    const [otherUser, setOtherUser] = useState<UserResult | null>(null);
    const [messages, setMessages] = useState<Message[]>([]);
    const [messageText, setMessageText] = useState("");
    const [socket, setSocket] = useState<Socket | null>(null);
    const [loading, setLoading] = useState(true);
    const [error, setError] = useState("");

    const otherUserIdRef = useRef<string | null>(null);

    // Connect to Socket.IO.
    useEffect(() => {
        if (!accessToken) {
            setSocket(null);
            return;
        }

        const newSocket = createSocket(accessToken);

        newSocket.on("connect_error", (err) => {
            console.error("Socket connection error:", err.message);
        });

        newSocket.on("new_message", (message: Message) => {
            const conversationUserId = otherUserIdRef.current;

            if (
                conversationUserId &&
                (message.senderId === conversationUserId ||
                    message.receiverId === conversationUserId)
            ) {
                setMessages((previous) => {
                    // Avoid adding the same message twice.
                    if (previous.some((item) => item.id === message.id)) {
                        return previous;
                    }

                    return [...previous, message];
                });
            }
        });

        setSocket(newSocket);

        return () => {
            newSocket.disconnect();
            setSocket(null);
        };
    }, [accessToken]);

    // Load the conversation selected from a friend's profile.
    const loadChat = useCallback(async () => {
        if (!accessToken || !profileUsername) {
            setLoading(false);
            return;
        }

        setLoading(true);
        setError("");
        setMessages([]);
        setOtherUser(null);
        otherUserIdRef.current = null;

        try {
            const userResponse = await fetch(
                `http://localhost:3000/users/${encodeURIComponent(
                    profileUsername,
                )}`,
                {
                    headers: {
                        Authorization: `Bearer ${accessToken}`,
                    },
                },
            );

            if (!userResponse.ok) {
                const data = await userResponse.json();
                throw new Error(data.error ?? "User not found");
            }

            const selectedUser: UserResult = await userResponse.json();

            // Prevent accidentally opening a conversation with yourself.
            if (selectedUser.id === user?.id) {
                throw new Error("You cannot chat with yourself.");
            }

            otherUserIdRef.current = selectedUser.id;
            setOtherUser(selectedUser);

            const messagesResponse = await fetch(
                `http://localhost:3000/messages/${selectedUser.id}`,
                {
                    headers: {
                        Authorization: `Bearer ${accessToken}`,
                    },
                },
            );

            if (!messagesResponse.ok) {
                const data = await messagesResponse.json();
                throw new Error(data.error ?? "Failed to load conversation");
            }

            const history: Message[] = await messagesResponse.json();
            setMessages(history);
        } catch (err) {
            otherUserIdRef.current = null;
            setOtherUser(null);
            setError(
                err instanceof Error
                    ? err.message
                    : "Failed to load conversation",
            );
        } finally {
            setLoading(false);
        }
    }, [accessToken, profileUsername, user?.id]);

    useEffect(() => {
        void loadChat();
    }, [loadChat]);

    // Send a message to the selected user.
    function sendMessage() {
        if (!socket || !otherUser || !messageText.trim() || !socket.connected) {
            return;
        }

        socket.emit("send_message", {
            receiverId: otherUser.id,
            content: messageText.trim(),
        });

        setMessageText("");
    }

    if (!accessToken) {
        return (
            <main className="min-h-screen bg-slate-950 p-8 text-white">
                Please log in to use chat.
            </main>
        );
    }

    return (
        <main className="min-h-screen bg-slate-950 p-6 text-white sm:p-8">
            <div className="mx-auto flex h-[80vh] max-w-4xl flex-col overflow-hidden rounded-2xl border border-slate-800 bg-slate-900">
                {/* Conversation header */}
                <header className="border-b border-slate-800 px-6 py-4">
                    <h1 className="text-lg font-semibold">
                        {otherUser
                            ? `Chat with ${
                                  otherUser.displayName || otherUser.username
                              }`
                            : "Chat"}
                    </h1>

                    {otherUser && (
                        <p className="text-sm text-slate-400">
                            @{otherUser.username}
                        </p>
                    )}
                </header>

                {/* Conversation content */}
                <section className="flex-1 space-y-3 overflow-y-auto p-6">
                    {loading ? (
                        <p className="text-center text-slate-400">
                            Loading conversation...
                        </p>
                    ) : error ? (
                        <p className="text-center text-red-400">{error}</p>
                    ) : !profileUsername ? (
                        <p className="text-center text-slate-400">
                            Open a friend's profile and press Message to start a
                            conversation.
                        </p>
                    ) : messages.length === 0 ? (
                        <p className="text-center text-slate-400">
                            No messages yet. Say hello!
                        </p>
                    ) : (
                        messages.map((message) => {
                            const isMine = message.senderId === user?.id;

                            return (
                                <div
                                    key={message.id}
                                    className={`flex ${
                                        isMine ? "justify-end" : "justify-start"
                                    }`}
                                >
                                    <div
                                        className={`max-w-[75%] rounded-2xl px-4 py-3 ${
                                            isMine
                                                ? "bg-blue-600"
                                                : "bg-slate-800"
                                        }`}
                                    >
                                        <p className="break-words">
                                            {message.content}
                                        </p>

                                        <p className="mt-1 text-xs opacity-60">
                                            {new Date(
                                                message.createdAt,
                                            ).toLocaleTimeString()}
                                        </p>
                                    </div>
                                </div>
                            );
                        })
                    )}
                </section>

                {/* Message input */}
                <footer className="border-t border-slate-800 p-4">
                    <form
                        className="flex gap-3"
                        onSubmit={(event) => {
                            event.preventDefault();
                            sendMessage();
                        }}
                    >
                        <input
                            type="text"
                            value={messageText}
                            onChange={(event) =>
                                setMessageText(event.target.value)
                            }
                            placeholder="Type a message..."
                            disabled={
                                !otherUser || loading || !socket?.connected
                            }
                            className="flex-1 rounded-lg border border-slate-700 bg-slate-800 px-4 py-3 text-sm outline-none focus:border-blue-500 disabled:opacity-50"
                        />

                        <button
                            type="submit"
                            disabled={
                                !otherUser ||
                                !messageText.trim() ||
                                loading ||
                                !socket?.connected
                            }
                            className="rounded-lg bg-blue-600 px-6 py-3 text-sm font-semibold hover:bg-blue-500 disabled:opacity-50"
                        >
                            Send
                        </button>
                    </form>
                </footer>
            </div>
        </main>
    );
}

