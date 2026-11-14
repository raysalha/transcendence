import { unlink } from "node:fs/promises";
import path from "node:path";
import { AVATAR_DIR, AVATAR_URL_PREFIX } from "../config/uploads.js";

const AVATAR_PREFIX = `${AVATAR_URL_PREFIX}/`;

export function avatarUrlFromFilename(filename: string): string {
  return `${AVATAR_PREFIX}${filename}`;
}

/**
 * Resolve a stored avatar URL to a file inside AVATAR_DIR.
 * Returns null for external URLs (for example a Google profile picture)
 * and for anything that tries to escape the uploads directory.
 */
export function localAvatarPath(avatarUrl: string | null | undefined): string | null {
  if (!avatarUrl?.startsWith(AVATAR_PREFIX)) {
    return null;
  }

  const filename = avatarUrl.slice(AVATAR_PREFIX.length);

  if (!filename || filename.includes("/") || filename.includes("\\") || filename.includes("..")) {
    return null;
  }

  const resolved = path.resolve(AVATAR_DIR, filename);
  const base = `${path.resolve(AVATAR_DIR)}${path.sep}`;

  return resolved.startsWith(base) ? resolved : null;
}

/** Best-effort deletion of a locally stored avatar. External URLs are ignored. */
export async function deleteLocalAvatar(avatarUrl: string | null | undefined): Promise<void> {
  const filePath = localAvatarPath(avatarUrl);

  if (!filePath) {
    return;
  }

  try {
    await unlink(filePath);
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code !== "ENOENT") {
      console.warn(`Failed to delete avatar file: ${filePath}`, error);
    }
  }
}
