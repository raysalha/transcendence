import { Router } from "express";
import { pool } from "../db.js";
import { createTodoSchema, updateTodoSchema } from "../schemas/todo.js";
import { requireAuth, type AuthenticatedRequest } from "../middleware/auth.js";

const router = Router();

router.use(requireAuth);

router.post("/", async (req: AuthenticatedRequest, res) => {
  const parsed = createTodoSchema.safeParse(req.body);

  if (!parsed.success) {
    res.status(400).json({
      error: parsed.error.issues,
    });
    return;
  }

  const { title } = parsed.data;

  const result = await pool.query(
    `
    INSERT INTO todos (
      id,
      user_id,
      title
    )
    VALUES (
      gen_random_uuid(),
      $1,
      $2
    )
    RETURNING *
    `,
    [req.userId, title],
  );

  res.status(201).json(result.rows[0]);
});

router.get("/", async (req: AuthenticatedRequest, res) => {
  const result = await pool.query(
    `
      SELECT *
      FROM todos
      WHERE user_id = $1
      ORDER BY created_at DESC
      `,
    [req.userId],
  );

  res.json(result.rows);
});

router.patch("/:id", async (req: AuthenticatedRequest, res) => {
  const parsed = updateTodoSchema.safeParse(req.body);

  if (!parsed.success) {
    res.status(400).json({
      error: parsed.error.issues,
    });
    return;
  }

  const { title, completed } = parsed.data;

  const result = await pool.query(
    `
      UPDATE todos
      SET
        title =
          COALESCE($1, title),
        completed =
          COALESCE($2, completed)
      WHERE
        id = $3
        AND user_id = $4
      RETURNING *
      `,
    [title ?? null, completed ?? null, req.params.id, req.userId],
  );

  if (result.rowCount === 0) {
    res.sendStatus(404);
    return;
  }

  res.json(result.rows[0]);
});

router.delete("/:id", async (req: AuthenticatedRequest, res) => {
  const result = await pool.query(
    `
      DELETE FROM todos
      WHERE
        id = $1
        AND user_id = $2
      `,
    [req.params.id, req.userId],
  );

  if (result.rowCount === 0) {
    res.sendStatus(404);
    return;
  }

  res.sendStatus(204);
});

export default router;
