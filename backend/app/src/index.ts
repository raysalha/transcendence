import express from "express";
import cors from "cors";
import { pool } from "./db.js";
import authRouter from "./routes/auth.js";
import { requireAuth, type AuthenticatedRequest } from "./middleware/auth.js";
import cookieParser from "cookie-parser";
import todoRouter from "./routes/todos.js";

const app = express();

app.use(cors());
app.use(express.json());
app.use(cookieParser());
app.use("/todos", todoRouter);

app.get("/health", async (_req, res) => {
  try {
    const result = await pool.query("SELECT NOW()");

    res.json({
      status: "ok",
      time: result.rows[0].now,
    });
  } catch (error) {
    console.error(error);

    res.status(500).json({
      status: "error",
      message: "Database connection failed",
    });
  }
});

app.get("/me", requireAuth, (req: AuthenticatedRequest, res) => {
  res.json({
    userId: req.userId,
  });
});

app.use("/auth", authRouter);

app.listen(3000, () => {
  console.log("Server running on port 3000");
});
