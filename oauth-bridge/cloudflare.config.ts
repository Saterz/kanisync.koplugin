import { bindings, defineConfig, exports } from "cf/config";
import * as entrypoint from "./src/index.ts" with { type: "cf-worker" };

export default defineConfig({
  worker: {
    name: "kanisync-oauth-bridge",
    compatibilityDate: "2027-01-01",
    previewUrls: false,
    entrypoint,
    env: {
      MAL_BASE_URL: bindings.text("https://myanimelist.net"),
      MAL_CLIENT_ID: bindings.text("e120cff2473a24918efe581db385a5de"),

      ANILIST_BASE_URL: bindings.text("https://anilist.co"),
      ANILIST_CLIENT_ID: bindings.text("40345"),
      ANILIST_CLIENT_SECRET: bindings.secret(),
    },
    exports: {
      SessionStore: exports.durableObject({ storage: "sqlite" }),
    },
  },
});
