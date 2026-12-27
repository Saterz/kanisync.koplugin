import { getCookie } from "hono/cookie";
import type { Context } from "hono";
import type { ContentfulStatusCode } from "hono/utils/http-status";
import type { SessionStore } from "../session";

export async function MALOAuthCallback(
  c: Context<{ Bindings: Env }>,
  sessionStore: () => DurableObjectStub<SessionStore>,
) {
  const authorizationCode = c.req.query("code");
  const state = c.req.query("state");
  if (!authorizationCode || !state) {
    return c.text("Missing OAuth parameters", 400);
  }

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

  if (session.provider !== "mal") {
    return c.json(
      {
        error: "Incompatible provider callback",
      },
      400,
    );
  }

  if (!(await sessionStore().hasState(sessionID, state))) {
    return c.json(
      {
        error:
          "The returned authorization code doesn't match the active session.",
      },
      400,
    );
  }

  if (!session.codeVerifier) {
    return c.json(
      {
        error: "Missing code verifier",
      },
      500,
    );
  }

  const tokenURL = new URL(c.env.MAL_BASE_URL);
  tokenURL.pathname = "/v1/oauth2/token";

  try {
    const response = await fetch(tokenURL, {
      method: "POST",
      headers: {
        "Content-Type": "application/x-www-form-urlencoded",
        Accept: "application/json",
      },
      body: new URLSearchParams({
        client_id: c.env.MAL_CLIENT_ID,
        grant_type: "authorization_code",
        code: authorizationCode,
        code_verifier: session.codeVerifier,
        redirect_uri: session.redirectURL,
      }),
    });

    if (!response.ok) {
      return c.json(
        { error: `MAL token exchange failed` },
        response.status as ContentfulStatusCode,
      );
    }

    const body: { access_token: string; refresh_token: string } =
      await response.json();

    await sessionStore().setTokens(
      sessionID,
      body.access_token,
      body.refresh_token,
    );
  } catch {
    return c.json(
      {
        error: "A network error occurred while exchanging the access token.",
      },
      502,
    );
  }

  return c.text("Access token received. You can return to KOReader.");
}
