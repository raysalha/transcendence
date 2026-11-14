import { mkdirSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

// Resolve against the backend root so uploads land in backend/uploads no matter
// which directory the process was started from.
const BACKEND_ROOT = fileURLToPath(new URL("../..", import.meta.url));

/**
 * Root directory for user-uploaded files. Can be overridden with UPLOAD_DIR
 * when the app is deployed outside Docker.
 */
export const UPLOAD_DIR = process.env.UPLOAD_DIR
  ? path.resolve(process.env.UPLOAD_DIR)
  : path.join(BACKEND_ROOT, "uploads");

export const AVATAR_DIR = path.join(UPLOAD_DIR, "avatars");

/** Public URL prefix; files are served from UPLOAD_DIR at this path. */
export const AVATAR_URL_PREFIX = "/uploads/avatars";

// Make sure the directory exists before the first upload request.
mkdirSync(AVATAR_DIR, { recursive: true });
