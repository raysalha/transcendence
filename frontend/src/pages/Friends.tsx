import { useCallback, useEffect, useState } from "react";
import { useAuth } from "../auth/AuthContext";

const API_URL = "http://localhost:3000";

interface UserResult {
    id: string;
    username: string;
    displayName: string | null;
}

interface FriendRequest {
    id: string;
    senderId: string;
    receiverId: string;
    status: "PENDING" | "ACCEPTED" | "DECLINED";
    sender?: UserResult;
    receiver?: UserResult;
}

async function apiRequest<T>(
    path: string,
    token: string,
    options: RequestInit = {},
): Promise<T> {
    const response = await fetch(`${API_URL}${path}`, {
        ...options,
        headers: {
            Authorization: `Bearer ${token}`,
            "Content-Type": "application/json",
            ...options.headers,
        },
    });

    const data = await response.json().catch(() => null);

    if (!response.ok) {
        throw new Error(data?.error ?? "Request failed");
    }

    return data as T;
}

export default function Friends() {
    const { accessToken } = useAuth();

    const [search, setSearch] = useState("");
    const [searchResults, setSearchResults] = useState<UserResult[]>([]);
    const [incoming, setIncoming] = useState<FriendRequest[]>([]);
    const [outgoing, setOutgoing] = useState<FriendRequest[]>([]);
    const [friends, setFriends] = useState<UserResult[]>([]);

    const [loading, setLoading] = useState(false);
    const [searching, setSearching] = useState(false);
    const [error, setError] = useState("");
    const [notice, setNotice] = useState("");

    const loadLists = useCallback(async () => {
        if (!accessToken) return;

        setLoading(true);
        setError("");

        try {
            const [incomingData, outgoingData, friendsData] = await Promise.all(
                [
                    apiRequest<FriendRequest[]>(
                        "/friends/requests/incoming",
                        accessToken,
                    ),
                    apiRequest<FriendRequest[]>(
                        "/friends/requests/outgoing",
                        accessToken,
                    ),
                    apiRequest<UserResult[]>("/friends", accessToken),
                ],
            );

            setIncoming(incomingData);
            setOutgoing(outgoingData);
            setFriends(friendsData);
        } catch (err) {
            setError(
                err instanceof Error ? err.message : "Failed to load friends",
            );
        } finally {
            setLoading(false);
        }
    }, [accessToken]);

    useEffect(() => {
        void loadLists();
    }, [loadLists]);

    async function searchUsers(event: React.FormEvent<HTMLFormElement>) {
        event.preventDefault();

        if (!accessToken || search.trim().length < 2) {
            setError("Enter at least 2 characters to search.");
            return;
        }

        setSearching(true);
        setError("");
        setNotice("");
        setSearchResults([]);

        try {
            const results = await apiRequest<UserResult[]>(
                `/users/search?username=${encodeURIComponent(search.trim())}`,
                accessToken,
            );

            setSearchResults(results);

            if (results.length === 0) {
                setNotice("No users found.");
            }
        } catch (err) {
            setError(err instanceof Error ? err.message : "Search failed");
        } finally {
            setSearching(false);
        }
    }

    async function sendRequest(userId: string) {
        if (!accessToken) return;

        setError("");
        setNotice("");

        try {
            await apiRequest<FriendRequest>(
                `/friends/requests/${encodeURIComponent(userId)}`,
                accessToken,
                { method: "POST" },
            );

            setNotice("Friend request sent.");
            await loadLists();
        } catch (err) {
            setError(
                err instanceof Error
                    ? err.message
                    : "Failed to send friend request",
            );
        }
    }

    async function respondToRequest(
        requestId: string,
        action: "accept" | "decline",
    ) {
        if (!accessToken) return;

        setError("");
        setNotice("");

        try {
            await apiRequest<FriendRequest>(
                `/friends/requests/${encodeURIComponent(requestId)}/${action}`,
                accessToken,
                { method: "PATCH" },
            );

            setNotice(
                action === "accept"
                    ? "Friend request accepted."
                    : "Friend request declined.",
            );

            await loadLists();
        } catch (err) {
            setError(
                err instanceof Error
                    ? err.message
                    : "Failed to respond to request",
            );
        }
    }

    async function removeFriend(friend: UserResult) {
        if (!accessToken) return;

        const name = friend.displayName || friend.username;

        if (
            !window.confirm(
                `Are you sure you want to remove ${name} as a friend?`,
            )
        ) {
            return;
        }

        setError("");
        setNotice("");

        try {
            await apiRequest<null>(
                `/friends/${encodeURIComponent(friend.id)}`,
                accessToken,
                { method: "DELETE" },
            );

            setNotice(`${name} was removed from your friends.`);
            await loadLists();
        } catch (err) {
            setError(
                err instanceof Error ? err.message : "Failed to remove friend",
            );
        }
    }

    function getRelationshipStatus(userId: string) {
        if (friends.some((friend) => friend.id === userId)) {
            return "Friends";
        }

        if (outgoing.some((request) => request.receiverId === userId)) {
            return "Request sent";
        }

        if (incoming.some((request) => request.senderId === userId)) {
            return "Request received";
        }

        return null;
    }

    if (!accessToken) {
        return (
            <main className="min-h-screen bg-slate-950 p-8 text-white">
                <p>Please log in to manage your friends.</p>
            </main>
        );
    }

    return (
        <main className="min-h-screen bg-slate-950 p-6 text-white sm:p-8">
            <div className="mx-auto max-w-5xl space-y-8">
                <header>
                    <h1 className="text-3xl font-bold">Friends</h1>
                    <p className="mt-2 text-slate-400">
                        Find people, manage requests, and see your friends.
                    </p>
                </header>

                {error && (
                    <div className="rounded-lg border border-red-800 bg-red-950/40 p-3 text-red-300">
                        {error}
                    </div>
                )}

                {notice && (
                    <div className="rounded-lg border border-emerald-800 bg-emerald-950/40 p-3 text-emerald-300">
                        {notice}
                    </div>
                )}

                {/* Search users */}
                <section className="rounded-2xl border border-slate-800 bg-slate-900 p-5">
                    <h2 className="mb-4 text-xl font-semibold">Find users</h2>

                    <form
                        onSubmit={searchUsers}
                        className="flex flex-col gap-3 sm:flex-row"
                    >
                        <input
                            value={search}
                            onChange={(event) => setSearch(event.target.value)}
                            placeholder="Search by username"
                            minLength={2}
                            className="min-w-0 flex-1 rounded-lg border border-slate-700 bg-slate-800 px-4 py-3 outline-none focus:border-blue-500"
                        />

                        <button
                            type="submit"
                            disabled={searching || search.trim().length < 2}
                            className="rounded-lg bg-blue-600 px-5 py-3 font-semibold hover:bg-blue-500 disabled:opacity-50"
                        >
                            {searching ? "Searching..." : "Search"}
                        </button>
                    </form>

                    <div className="mt-4 space-y-3">
                        {searchResults.map((result) => {
                            const status = getRelationshipStatus(result.id);

                            return (
                                <div
                                    key={result.id}
                                    className="flex flex-col gap-3 rounded-xl border border-slate-800 p-4 sm:flex-row sm:items-center sm:justify-between"
                                >
                                    <div>
                                        <p className="font-medium">
                                            {result.displayName ||
                                                result.username}
                                        </p>
                                        <p className="text-sm text-slate-400">
                                            @{result.username}
                                        </p>
                                    </div>

                                    {status === "Friends" ? (
                                        <span className="text-sm text-emerald-400">
                                            Friends
                                        </span>
                                    ) : status === "Request sent" ? (
                                        <span className="text-sm text-slate-400">
                                            Request sent
                                        </span>
                                    ) : status === "Request received" ? (
                                        <button
                                            onClick={() => {
                                                const request = incoming.find(
                                                    (item) =>
                                                        item.senderId ===
                                                        result.id,
                                                );

                                                if (request) {
                                                    void respondToRequest(
                                                        request.id,
                                                        "accept",
                                                    );
                                                }
                                            }}
                                            className="rounded-lg bg-emerald-600 px-4 py-2 font-medium hover:bg-emerald-500"
                                        >
                                            Accept request
                                        </button>
                                    ) : (
                                        <button
                                            onClick={() =>
                                                void sendRequest(result.id)
                                            }
                                            className="rounded-lg bg-blue-600 px-4 py-2 font-medium hover:bg-blue-500"
                                        >
                                            Add friend
                                        </button>
                                    )}
                                </div>
                            );
                        })}
                    </div>
                </section>

                {/* Incoming requests */}
                <section className="rounded-2xl border border-slate-800 bg-slate-900 p-5">
                    <h2 className="mb-4 text-xl font-semibold">
                        Incoming requests ({incoming.length})
                    </h2>

                    {incoming.length === 0 ? (
                        <p className="text-slate-400">
                            No pending incoming requests.
                        </p>
                    ) : (
                        <div className="space-y-3">
                            {incoming.map((request) => (
                                <div
                                    key={request.id}
                                    className="flex flex-col gap-3 rounded-xl border border-slate-800 p-4 sm:flex-row sm:items-center sm:justify-between"
                                >
                                    <div>
                                        <p className="font-medium">
                                            {request.sender?.displayName ||
                                                request.sender?.username ||
                                                request.senderId}
                                        </p>
                                        {request.sender?.username && (
                                            <p className="text-sm text-slate-400">
                                                @{request.sender.username}
                                            </p>
                                        )}
                                    </div>

                                    <div className="flex gap-2">
                                        <button
                                            onClick={() =>
                                                void respondToRequest(
                                                    request.id,
                                                    "accept",
                                                )
                                            }
                                            className="rounded-lg bg-emerald-600 px-4 py-2 font-medium hover:bg-emerald-500"
                                        >
                                            Accept
                                        </button>

                                        <button
                                            onClick={() =>
                                                void respondToRequest(
                                                    request.id,
                                                    "decline",
                                                )
                                            }
                                            className="rounded-lg bg-slate-700 px-4 py-2 font-medium hover:bg-slate-600"
                                        >
                                            Decline
                                        </button>
                                    </div>
                                </div>
                            ))}
                        </div>
                    )}
                </section>

                {/* Outgoing requests */}
                <section className="rounded-2xl border border-slate-800 bg-slate-900 p-5">
                    <h2 className="mb-4 text-xl font-semibold">
                        Sent requests ({outgoing.length})
                    </h2>

                    {outgoing.length === 0 ? (
                        <p className="text-slate-400">
                            No pending outgoing requests.
                        </p>
                    ) : (
                        <div className="space-y-3">
                            {outgoing.map((request) => (
                                <div
                                    key={request.id}
                                    className="rounded-xl border border-slate-800 p-4"
                                >
                                    <p className="font-medium">
                                        {request.receiver?.displayName ||
                                            request.receiver?.username ||
                                            request.receiverId}
                                    </p>
                                    {request.receiver?.username && (
                                        <p className="text-sm text-slate-400">
                                            @{request.receiver.username}
                                        </p>
                                    )}
                                    <p className="mt-1 text-sm text-amber-400">
                                        Pending
                                    </p>
                                </div>
                            ))}
                        </div>
                    )}
                </section>

                {/* Friends list */}
                <section className="rounded-2xl border border-slate-800 bg-slate-900 p-5">
                    <div className="mb-4 flex items-center justify-between">
                        <h2 className="text-xl font-semibold">
                            My friends ({friends.length})
                        </h2>

                        <button
                            onClick={() => void loadLists()}
                            disabled={loading}
                            className="rounded-lg bg-slate-800 px-3 py-2 text-sm hover:bg-slate-700 disabled:opacity-50"
                        >
                            {loading ? "Refreshing..." : "Refresh"}
                        </button>
                    </div>

                    {friends.length === 0 ? (
                        <p className="text-slate-400">
                            No friends yet. Search for someone to get started.
                        </p>
                    ) : (
                        <div className="grid gap-3 sm:grid-cols-2">
                            {friends.map((friend) => (
                                <div
                                    key={friend.id}
                                    className="flex items-center justify-between gap-3 rounded-xl border border-slate-800 p-4"
                                >
                                    <div className="min-w-0">
                                        <p className="font-medium">
                                            {friend.displayName ||
                                                friend.username}
                                        </p>
                                        <p className="text-sm text-slate-400">
                                            @{friend.username}
                                        </p>
                                    </div>

                                    <button
                                        type="button"
                                        onClick={() =>
                                            void removeFriend(friend)
                                        }
                                        className="shrink-0 rounded-lg bg-red-900/60 px-3 py-2 text-sm font-medium text-red-300 hover:bg-red-800"
                                    >
                                        Remove friend
                                    </button>
                                </div>
                            ))}
                        </div>
                    )}
                </section>
            </div>
        </main>
    );
}

