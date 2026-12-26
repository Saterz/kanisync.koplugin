import { Hono } from "hono";
import { PairPage } from "./pair/index.tsx";
import { getCookie, setCookie } from "hono/cookie";
import { exports } from "cloudflare:workers";
import { SessionStore } from "./session.ts";
import type { ContentfulStatusCode } from "hono/utils/http-status";

export { SessionStore };

const app = new Hono<{ Bindings: Env }>();

function sessionStore() {
  return exports.SessionStore.getByName("global");
}

function generateSecret(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(32));

  return btoa(String.fromCharCode(...bytes))
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=/g, "");
}

async function hashSecret(secret: string): Promise<string> {
  const data = new TextEncoder().encode(secret);
  const hash = await crypto.subtle.digest("SHA-256", data);

  return Array.from(new Uint8Array(hash))
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");
}

function generatePairingCode(): string {
  const alphabet = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ";
  const random = crypto.getRandomValues(new Uint8Array(8));

  return Array.from(random, (byte) => alphabet[byte % alphabet.length]).join(
    "",
  );
}

app.post("/session/new", async (c) => {
  const sessionID = crypto.randomUUID();
  const pollingSecret = generateSecret();
  const pollingSecretHash = await hashSecret(pollingSecret);
  const pairingCode = generatePairingCode();
  const state = generateSecret();
  const codeVerifier = generateSecret();

  const currentURLOrigin = new URL(c.req.url).origin;
  const redirectURL = String(new URL(currentURLOrigin + "/oauth/callback"));

  const authorizationURL = new URL(c.env.MAL_BASE_URL);
  authorizationURL.pathname = "/v1/oauth2/authorize";
  authorizationURL.searchParams.set("response_type", "code");
  authorizationURL.searchParams.set("client_id", c.env.MAL_CLIENT_ID);
  authorizationURL.searchParams.set("state", state);
  authorizationURL.searchParams.set("redirect_uri", redirectURL);
  authorizationURL.searchParams.set("code_challenge", codeVerifier);
  authorizationURL.searchParams.set("code_challenge_method", "plain");

  await sessionStore().create({
    ID: sessionID,
    pollingSecretHash,
    pairingCode,
    state,
    codeVerifier,
    authorizationURL: authorizationURL.toString(),
    redirectURL,
  });

  return c.json(
    {
      session_id: sessionID,
      polling_secret: pollingSecret,
      pairing_code: pairingCode,
    },
    200,
  );
});

app.get("/session/:id/retrieve", async (c) => {
  const sessionID = c.req.param("id");
  const session = await sessionStore().get(sessionID);
  if (!session) {
    return c.json(
      {
        error: "This session doesn't exist",
      },
      404,
    );
  }

  const pollingSecret = c.req
    .header("Authorization")
    ?.replace(/^Bearer\s+/i, "");

  if (
    !pollingSecret ||
    (await hashSecret(pollingSecret)) !== session?.pollingSecretHash
  ) {
    return c.json(
      {
        error: "Invalid polling secret",
      },
      401,
    );
  }

  if (session.accessToken && session.refreshToken) {
    await sessionStore().delete(sessionID);
    return c.json(
      {
        access_token: session.accessToken,
        refresh_token: session.refreshToken,
      },
      200,
      {
        "Cache-Control": "no-store",
      },
    );
  }

  return c.body(null);
});

app.get("/oauth/callback", async (c) => {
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

  if (!(await sessionStore().hasState(sessionID, state))) {
    return c.json(
      {
        error:
          "The returned authorization code doesn't match the active session.",
      },
      400,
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
});

app.get("/device", (c) => c.html(String(PairPage({}))));

app.post("/device", async (c) => {
  const pairingCode = c.req.query("pairingCode");

  if (!pairingCode) {
    return c.json(
      {
        error: "No pairing code given",
      },
      400,
    );
  }

  const session = await sessionStore().findByPairingCode(pairingCode);

  if (!session) {
    return c.json(
      {
        error: "No session matches this pairing code",
      },
      400,
    );
  }

  setCookie(c, "session-id", session.ID, {
    path: "/",
    httpOnly: true,
    secure: true,
    sameSite: "Lax",
    maxAge: 60 * 60, // 1 hour
  });

  return c.json({ authorization_url: session.authorizationURL });
});

export default app;
