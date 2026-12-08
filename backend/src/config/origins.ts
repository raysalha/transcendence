import type { CorsOptionsDelegate } from "cors";

export function frontendOrigin(api: URL): string | undefined {
  if (api.port === "3000") return `${api.protocol}//${api.hostname}:8080`;
  if (api.port === "3001") return `${api.protocol}//${api.hostname}:8081`;
  if (!api.port && api.hostname.startsWith("api.")) {
    return `${api.protocol}//${api.hostname.slice(4)}`;
  }
}

export const corsSettings: CorsOptionsDelegate = ({ headers }, done) => {
  const protocol = headers["x-forwarded-proto"] === "https" ? "https:" : "http:";
  const api = URL.parse(`${protocol}//${headers.host ?? ""}`);
  const origin = api && frontendOrigin(api);
  done(null, { origin: !!origin && headers.origin === origin, credentials: true });
};
