import type { Context } from "hono";
import type { SessionStore } from "../session";
import { getCookie } from "hono/cookie";
import type { ContentfulStatusCode } from "hono/utils/http-status";
import { createFailHandler, USER_AGENT } from "./common";

export async function AniListOAuthCallback(
  c: Context<{ Bindings: Env }>,
  sessionStore: () => DurableObjectStub<SessionStore>,
) {
  const sessionID = getCookie(c, "session-id");
  if (!sessionID) {
    return c.json(
      {
        error: "No active session. Pair the device first.",
      },
      401,
    );
  }

  const session = await sessionStore().get(sessionID);
  if (!session) {
    return c.json(
      {
        error: "No session match the saved session ID",
      },
      400,
    );
  }

  if (session.provider !== "anilist") {
    return c.json(
      {
        error: "Incompatible provider callback",
      },
      400,
    );
  }

  const fail = createFailHandler(c, sessionStore, session);

  const authorizationCode = c.req.query("code");
  if (!authorizationCode) {
    return fail("Missing authorization code", 400);
  }

  try {
    const tokenURL = new URL(c.env.ANILIST_BASE_URL);
    tokenURL.pathname = "/api/v2/oauth/token";

    const response = await fetch(tokenURL, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Accept: "application/json",
        "User-Agent": USER_AGENT,
      },
      body: JSON.stringify({
        grant_type: "authorization_code",
        client_id: c.env.ANILIST_CLIENT_ID,
        client_secret: c.env.ANILIST_CLIENT_SECRET,
        redirect_uri: session.redirectURL,
        code: authorizationCode,
      }),
    });

    if (!response.ok) {
      return fail(
        "AniList token exchange failed",
        response.status as ContentfulStatusCode,
      );
    }

    const body: { access_token: string } = await response.json();

    await sessionStore().setTokens(sessionID, body.access_token);
  } catch {
    return fail(
      "A network error occurred while exchanging the access token.",
      502,
    );
  }

  return c.text("Access token received. You can return to KOReader.");
}
