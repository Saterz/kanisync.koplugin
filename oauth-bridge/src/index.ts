import { Context, Hono } from "hono";
import { PairPage } from "./pair/index.tsx";
import { deleteCookie, setCookie } from "hono/cookie";
import { exports } from "cloudflare:workers";
import { SessionStore, type Session } from "./session.ts";
import { MALOAuthCallback, MALRefreshToken } from "./provider/mal.ts";
import { AniListOAuthCallback } from "./provider/anilist.ts";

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

async function authenticateSession(
  c: Context<{ Bindings: Env }>,
  session: Session,
) {
  const pollingSecret = c.req
    .header("Authorization")
    ?.replace(/^Bearer\s+/i, "");

  if (
    !pollingSecret ||
    (await hashSecret(pollingSecret)) !== session.pollingSecretHash
  ) {
    return false;
  }

  return true;
}

app.post("/session/new", async (c) => {
  const provider = c.req.query("provider");
  if (!provider) {
    return c.json(
      {
        error: "A provider is required",
      },
      400,
    );
  } else if (provider !== "anilist" && provider !== "mal") {
    return c.json(
      {
        error: "Invalid provider",
      },
      400,
    );
  }

  const sessionID = crypto.randomUUID();
  const pollingSecret = generateSecret();
  const pollingSecretHash = await hashSecret(pollingSecret);
  const pairingCode = generatePairingCode();
  let state: string | undefined;
  let codeVerifier: string | undefined;

  const currentURLOrigin = new URL(c.req.url).origin;
  const redirectURL = String(
    new URL(currentURLOrigin + `/oauth/callback/${provider}`),
  );

  let authorizationURL: URL;

  switch (provider) {
    case "anilist":
      authorizationURL = new URL(c.env.ANILIST_BASE_URL);
      authorizationURL.pathname = "/api/v2/oauth/authorize";
      authorizationURL.searchParams.set("client_id", c.env.ANILIST_CLIENT_ID);
      authorizationURL.searchParams.set("redirect_uri", redirectURL);
      authorizationURL.searchParams.set("response_type", "code");
      break;

    case "mal":
      state = generateSecret();
      codeVerifier = generateSecret();

      authorizationURL = new URL(c.env.MAL_BASE_URL);
      authorizationURL.pathname = "/v1/oauth2/authorize";
      authorizationURL.searchParams.set("response_type", "code");
      authorizationURL.searchParams.set("client_id", c.env.MAL_CLIENT_ID);
      authorizationURL.searchParams.set("state", state);
      authorizationURL.searchParams.set("redirect_uri", redirectURL);
      authorizationURL.searchParams.set("code_challenge", codeVerifier);
      authorizationURL.searchParams.set("code_challenge_method", "plain");
      break;
  }

  await sessionStore().create({
    ID: sessionID,
    provider,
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

  if (!(await authenticateSession(c, session))) {
    return c.json(
      {
        error: "Invalid polling secret",
      },
      401,
    );
  }

  if (session.accessToken) {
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

app.post("/session/:id/cancel", async (c) => {
  const sessionID = c.req.param("id");
  const session = await sessionStore().get(sessionID);
  if (!session) {
    return c.body(null, 204);
  }

  if (!(await authenticateSession(c, session))) {
    return c.json(
      {
        error: "Invalid polling secret",
      },
      401,
    );
  }

  await sessionStore().delete(sessionID);
  deleteCookie(c, "session-id");

  return c.body(null, 204);
});

app.get("/oauth/callback/anilist", async (c) => {
  return AniListOAuthCallback(c, sessionStore);
});

app.get("/oauth/callback/mal", async (c) => {
  return MALOAuthCallback(c, sessionStore);
});

app.post("/oauth/refresh/mal", async (c) => {
  return MALRefreshToken(c);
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
