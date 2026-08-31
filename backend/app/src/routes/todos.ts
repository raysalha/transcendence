import { Router } from "express";
import { prisma } from "../prisma.js";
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

  const todo = await prisma.todo.create({
    data: {
      title,
      userId: req.userId,
    },
  });

  res.status(201).json(todo);
});

router.get("/", async (req: AuthenticatedRequest, res) => {
  const todos = await prisma.todo.findMany({
    where: {
      userId: req.userId,
    },
    orderBy: {
      createdAt: "desc",
    },
  });

  res.json(todos);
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

  const result = await prisma.todo.updateMany({
    where: {
      id: req.params.id,
      userId: req.userId,
    },
    data: {
      ...(title !== undefined && { title }),
      ...(completed !== undefined && { completed }),
    },
  });

  if (result.count === 0) {
    res.sendStatus(404);
    return;
  }

  const todo = await prisma.todo.findUnique({
    where: {
      id: req.params.id,
    },
  });

  res.json(todo);
});

router.delete("/:id", async (req: AuthenticatedRequest, res) => {
  const result = await prisma.todo.deleteMany({
    where: {
      id: req.params.id,
      userId: req.userId,
    },
  });

  if (result.count === 0) {
    res.sendStatus(404);
    return;
  }

  res.sendStatus(204);
});

export default router;
