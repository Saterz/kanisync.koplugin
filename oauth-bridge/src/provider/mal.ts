import { getCookie } from "hono/cookie";
import type { Context } from "hono";
import type { ContentfulStatusCode } from "hono/utils/http-status";
import type { SessionStore } from "../session";
import { createFailHandler, USER_AGENT } from "./common";

function malTokenURL(c: Context<{ Bindings: Env }>): URL {
  const tokenURL = new URL(c.env.MAL_BASE_URL);
  tokenURL.pathname = "/v1/oauth2/token";
  return tokenURL;
}

export async function MALOAuthCallback(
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

  if (session.provider !== "mal") {
    return c.json(
      {
        error: "Incompatible provider callback",
      },
      400,
    );
  }

  const fail = createFailHandler(c, sessionStore, session);

  const authorizationCode = c.req.query("code");
  const state = c.req.query("state");
  if (!authorizationCode || !state) {
    return fail("Missing OAuth parameters", 400);
  }

  if (!(await sessionStore().hasState(sessionID, state))) {
    return fail(
      "The returned authorization code doesn't match the active session.",
      400,
    );
  }

  if (!session.codeVerifier) {
    return fail("Missing code verifier", 500);
  }

  try {
    const response = await fetch(malTokenURL(c), {
      method: "POST",
      headers: {
        "Content-Type": "application/x-www-form-urlencoded",
        Accept: "application/json",
        "User-Agent": USER_AGENT,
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
      return fail(
        "MAL token exchange failed",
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
    return fail(
      "A network error occurred while exchanging the access token.",
      502,
    );
  }

  return c.text("Access token received. You can return to KOReader.");
}

export async function MALRefreshToken(c: Context<{ Bindings: Env }>) {
  let body: { refresh_token?: string } | null;
  try {
    body = await c.req.json();
  } catch {
    return c.json({ error: "Invalid request body" }, 400);
  }

  const refreshToken = body?.refresh_token;
  if (typeof refreshToken !== "string" || refreshToken === "") {
    return c.json({ error: "A refresh token is required" }, 400);
  }

  try {
    const response = await fetch(malTokenURL(c), {
      method: "POST",
      headers: {
        "Content-Type": "application/x-www-form-urlencoded",
        Accept: "application/json",
        "User-Agent": USER_AGENT,
      },
      body: new URLSearchParams({
        client_id: c.env.MAL_CLIENT_ID,
        grant_type: "refresh_token",
        refresh_token: refreshToken,
      }),
    });

    if (!response.ok) {
      return c.json(
        { error: "MAL token refresh failed" },
        response.status as ContentfulStatusCode,
      );
    }

    const tokens: { access_token: string; refresh_token: string } =
      await response.json();

    return c.json(
      {
        access_token: tokens.access_token,
        refresh_token: tokens.refresh_token,
      },
      200,
      { "Cache-Control": "no-store" },
    );
  } catch {
    return c.json(
      { error: "A network error occurred while refreshing the access token." },
      502,
    );
  }
}
