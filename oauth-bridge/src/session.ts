import { DurableObject } from "cloudflare:workers";

export interface Session {
  ID: string;
  provider: "anilist" | "mal";
  pollingSecretHash: string;
  pairingCode: string | null;
  authorizationURL: string;
  redirectURL: string;
  state?: string;
  codeVerifier?: string;
  accessToken?: string;
  refreshToken?: string;
}

export class SessionStore extends DurableObject<Env> {
  async create(session: Session): Promise<void> {
    await this.ctx.storage.put(`session:${session.ID}`, session);
  }

  async get(id: string): Promise<Session | undefined> {
    const key = `session:${id}`;
    return await this.ctx.storage.get<Session>(key);
  }

  async delete(id: string): Promise<void> {
    const key = `session:${id}`;
    await this.ctx.storage.delete(key);
  }

  async findByPairingCode(pairingCode: string): Promise<Session | undefined> {
    const sessions = await this.ctx.storage.list<Session>({
      prefix: "session:",
    });
    for (const session of sessions.values()) {
      if (session.pairingCode === pairingCode) {
        const key = `session:${session.ID}`;
        session.pairingCode = null;
        await this.ctx.storage.put(key, session);
        return session;
      }
    }
    return undefined;
  }

  async hasState(id: string, state: string): Promise<boolean> {
    const key = `session:${id}`;
    const session = await this.ctx.storage.get<Session>(key);
    if (!session) return false;

    const hasState = session.state === state;
    session.state = undefined;
    await this.ctx.storage.put(key, session);

    return hasState;
  }

  async setTokens(
    id: string,
    accessToken: string,
    refreshToken?: string,
  ): Promise<void> {
    const key = `session:${id}`;
    const session = await this.ctx.storage.get<Session>(key);
    if (!session) return;
    session.accessToken = accessToken;
    session.refreshToken = refreshToken;
    await this.ctx.storage.put(key, session);
  }
}
