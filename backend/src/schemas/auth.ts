import { z } from "zod";

export const registerSchema = z.object({
  displayName: z
    .string({ error: "Display name must be text" })
    .trim()
    .max(50, "Display name must be at most 50 characters")
    .optional(),
  username: z
    .string({ error: "Username is required" })
    .trim()
    .min(3, "Username must be at least 3 characters")
    .max(32, "Username must be at most 32 characters")
    .regex(/^[a-z0-9_]+$/, "Username can only contain lowercase letters, numbers, and underscores"),
  email: z.email({ error: "Enter a valid email address" }),
  password: z
    .string({ error: "Password is required" })
    .min(8, "Password must be at least 8 characters")
    .max(128, "Password must be at most 128 characters"),
  acceptedLegal: z.literal(true, {
    error: "You must accept the Terms of Service and Privacy Policy",
  }),
});

export const googleCompleteSchema = z.object({
  pendingToken: z.string({ error: "Missing Google sign-in token" }).min(1, "Missing Google sign-in token"),
  acceptedLegal: z.literal(true, {
    error: "You must accept the Terms of Service and Privacy Policy",
  }),
});

// Format Zod issues into a single readable sentence.
export function formatZodError(error: z.ZodError): string {
  const messages = [...new Set(error.issues.map((issue) => issue.message))];

  if (messages.length === 0) return "Invalid input";

  return messages.map((message) => (/[.!?]$/.test(message) ? message : `${message}.`)).join(" ");
}

export const loginSchema = z.object({
  email: z.email(),
  password: z.string().min(1),
});

export const changePasswordSchema = z.object({
  currentPassword: z.string().optional(),
  newPassword: z.string().min(8),
});

export const updateProfileSchema = z.object({
  username: z.string().trim().min(3).max(32).regex(/^[a-z0-9_]+$/).optional(),
  displayName: z.union([z.string().trim().max(50), z.null()]).optional(),
});

export const deleteAccountSchema = z.object({
  username: z.string().trim().min(1),
  password: z.string().optional(),
});

export const surveySchema = z
  .object({
    marioPartyFamiliarity: z.enum(["played", "heard_not_played", "never"], {
      error: "Please answer the Mario Party question",
    }),
    is42Student: z.boolean({ error: "Please answer whether you are a 42 student" }),
    intraUsername: z.string().trim().max(64, "Intra username must be at most 64 characters").optional(),
  })
  .superRefine((data, ctx) => {
    if (data.is42Student) {
      const intra = (data.intraUsername ?? "").trim();
      if (!intra) {
        ctx.addIssue({
          code: z.ZodIssueCode.custom,
          path: ["intraUsername"],
          message: "Intra username is required for 42 students",
        });
      }
    }
  });

