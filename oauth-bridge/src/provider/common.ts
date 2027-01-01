import type { Context } from "hono";
import type { ContentfulStatusCode } from "hono/utils/http-status";
import type { Session, SessionStore } from "../session";

// Provider APIs sit behind Cloudflare's WAF, which blocks requests from
// Cloudflare Workers' egress when they carry no browser-like User-Agent.
export const USER_AGENT =
  "Mozilla/5.0 (compatible; Kanisync/1.0; +https://github.com/Saterz/kanisync.koplugin)";

export function createFailHandler(
  c: Context<{ Bindings: Env }>,
  sessionStore: () => DurableObjectStub<SessionStore>,
  session: Session,
) {
  return async (error: string, status: ContentfulStatusCode) => {
    if (session.pairingCode === null) {
      await sessionStore().delete(session.ID);
    }
    return c.json({ error }, status);
  };
}
