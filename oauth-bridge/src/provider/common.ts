import type { Context } from "hono";
import type { ContentfulStatusCode } from "hono/utils/http-status";
import type { Session, SessionStore } from "../session";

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
