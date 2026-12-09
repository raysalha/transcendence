import { randomUUID } from "node:crypto";
import { unlink } from "node:fs/promises";
import path from "node:path";
import { Router, type NextFunction, type Response } from "express";
import multer from "multer";
import sharp from "sharp";
import { AVATAR_DIR } from "../config/uploads.js";
import { prisma } from "../prisma.js";
import { emitGlobal } from "../realtime.js";
import { requireAccount, type AuthenticatedRequest } from "../middleware/auth.js";
import { avatarUrlFromFilename, deleteLocalAvatar } from "../utils/avatars.js";

const router = Router();

const MAX_AVATAR_BYTES = 5 * 1024 * 1024;
const AVATAR_SIZE = 512;
const MAX_INPUT_PIXELS = 25_000_000;
const ALLOWED_MIME_TYPES = new Set(["image/jpeg", "image/png", "image/webp"]);

class AvatarValidationError extends Error {}

const upload = multer({
  storage: multer.memoryStorage(),
  limits: {
    files: 1,
    fileSize: MAX_AVATAR_BYTES,
  },
  fileFilter: (_req, file, callback) => {
    if (!ALLOWED_MIME_TYPES.has(file.mimetype)) {
      callback(new AvatarValidationError("Use a JPG, PNG, or WebP image."));
      return;
    }

    callback(null, true);
  },
});

function uploadSingleAvatar(req: AuthenticatedRequest, res: Response, next: NextFunction) {
  upload.single("avatar")(req, res, (error: unknown) => {
    if (!error) {
      next();
      return;
    }

    if (error instanceof multer.MulterError) {
      if (error.code === "LIMIT_FILE_SIZE") {
        res.status(400).json({ error: "Image must be 5 MB or smaller." });
        return;
      }

      res.status(400).json({ error: "Could not upload that image." });
      return;
    }

    if (error instanceof AvatarValidationError) {
      res.status(400).json({ error: error.message });
      return;
    }

    console.error(error);
    res.status(400).json({ error: "Could not upload that image." });
  });
}

async function safeUnlink(filePath: string) {
  try {
    await unlink(filePath);
  } catch {
    // The file may already be gone; nothing else to do.
  }
}

router.post("/users/me/avatar", requireAccount, uploadSingleAvatar, async (req: AuthenticatedRequest, res) => {
  const userId = req.userId;

  if (!userId) {
    res.status(401).json({ error: "Unauthorized" });
    return;
  }

  if (!req.file) {
    res.status(400).json({ error: "Choose an image to upload." });
    return;
  }

  try {
    const current = await prisma.user.findUnique({
      where: { id: userId },
      select: { avatarUrl: true },
    });

    if (!current) {
      res.status(404).json({ error: "User not found" });
      return;
    }

    const filename = `${randomUUID()}.webp`;
    const outputPath = path.join(AVATAR_DIR, filename);

    try {
      await sharp(req.file.buffer, { limitInputPixels: MAX_INPUT_PIXELS })
        .rotate()
        .resize(AVATAR_SIZE, AVATAR_SIZE, { fit: "cover", position: "centre" })
        .webp({ quality: 85 })
        .toFile(outputPath);
    } catch (error) {
      console.warn("Rejected avatar image:", error);
      await safeUnlink(outputPath);
      res.status(400).json({ error: "That file is not a valid image." });
      return;
    }

    const avatarUrl = avatarUrlFromFilename(filename);

    let updated: {
      id: string;
      username: string;
      displayName: string | null;
      avatarUrl: string | null;
    };

    try {
      updated = await prisma.user.update({
        where: { id: userId },
        data: { avatarUrl },
        select: {
          id: true,
          username: true,
          displayName: true,
          avatarUrl: true,
        },
      });
    } catch (error) {
      await safeUnlink(outputPath);
      throw error;
    }

    await deleteLocalAvatar(current.avatarUrl);

    emitGlobal("profile:updated", { user: updated });

    res.json({ avatarUrl });
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to save avatar" });
  }
});

router.delete("/users/me/avatar", requireAccount, async (req: AuthenticatedRequest, res) => {
  const userId = req.userId;

  if (!userId) {
    res.status(401).json({ error: "Unauthorized" });
    return;
  }

  try {
    const user = await prisma.user.findUnique({
      where: { id: userId },
      select: { avatarUrl: true },
    });

    if (!user) {
      res.status(404).json({ error: "User not found" });
      return;
    }

    await prisma.user.update({
      where: { id: userId },
      data: { avatarUrl: null },
    });

    await deleteLocalAvatar(user.avatarUrl);

    const updated = await prisma.user.findUnique({
      where: { id: userId },
      select: {
        id: true,
        username: true,
        displayName: true,
        avatarUrl: true,
      },
    });

    if (updated) {
      emitGlobal("profile:updated", { user: updated });
    }

    res.json({ avatarUrl: null });
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to remove avatar" });
  }
});

export default router;
