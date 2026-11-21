import type { ErrorRequestHandler, NextFunction, Request, Response } from "express";

type ErrorPayload = { error: string; status: number; details?: unknown };

function toErrorPayload(body: unknown, status: number): ErrorPayload {
  if (body && typeof body === "object" && !Array.isArray(body)) {
    const record = body as Record<string, unknown>;
    const details = record.details ?? (typeof record.error === "object" ? record.error : undefined);
    const message = typeof record.error === "string" && record.error ? record.error : "Request failed";
    return details === undefined ? { error: message, status } : { error: message, status, details };
  }

  return {
    error: typeof body === "string" && body ? body : "Request failed",
    status,
  };
}

// The UI shows the message, while HTTP 200 keeps expected failures out of the browser console.
export function softErrors(_req: Request, res: Response, next: NextFunction): void {
  const json = res.json.bind(res);
  const send = res.send.bind(res);

  res.json = ((body?: unknown) => {
    if (res.statusCode < 400) return json(body);
    const payload = toErrorPayload(body, res.statusCode);
    res.statusCode = 200;
    return json(payload);
  }) as typeof res.json;

  res.send = ((body?: unknown) => {
    if (res.statusCode < 400) return send(body);
    const payload = toErrorPayload(body, res.statusCode);
    res.statusCode = 200;
    return res.json(payload);
  }) as typeof res.send;

  next();
}

export const softErrorHandler: ErrorRequestHandler = (error, _req, res, _next) => {
  if (res.headersSent) return;
  console.error(error);

  const status = typeof (error as { status?: unknown })?.status === "number"
    ? (error as { status: number }).status
    : 500;
  const message = status >= 400 && status < 500 ? "Invalid request" : "Internal server error";
  res.status(200).json({ error: message, status });
};
