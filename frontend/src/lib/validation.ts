// Normalize a username and return the first validation error, if any.
export function validateUsername(value: string): { username: string; error: string | null } {
  const username = value.trim().toLowerCase();

  if (!/^[a-z0-9_]+$/.test(username))
    return { username, error: "Username can only contain lowercase letters, numbers, and underscores" };

  if (username.length < 3)
    return { username, error: "Username must be at least 3 characters" };

  return { username, error: null };
}
