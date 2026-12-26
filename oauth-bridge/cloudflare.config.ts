import { bindings, defineConfig, exports } from "cf/config";
import * as entrypoint from "./src/index.ts" with { type: "cf-worker" };

export default defineConfig({
  worker: {
    name: "oauth-bridge",
    compatibilityDate: "2026-12-17",
    entrypoint,
    env: {
      MAL_BASE_URL: bindings.text(
        "https://myanimelist.net",
      ),
      MAL_CLIENT_ID: bindings.text("e120cff2473a24918efe581db385a5de"),
    },
    exports: {
      SessionStore: exports.durableObject({ storage: "sqlite" }),
    },
  },
});
