import type { FC } from "hono/jsx";
import styles from "./pair.css?raw";
import script from "./pair.js?raw";

const CODE_LENGTH = 8;

export const PairPage: FC = () => (
  <html lang="en">
    <head>
      <meta charset="utf-8" />
      <meta name="viewport" content="width=device-width, initial-scale=1" />
      <title>Kanisync - Pair device</title>
      <style>{styles}</style>
    </head>
    <body>
      <main>
        <h1>Pair your device</h1>
        <p>Enter the pairing code shown in KOReader.</p>
        <form id="pair-form" novalidate>
          <input
            id="code"
            name="code"
            type="text"
            inputmode="text"
            autocomplete="one-time-code"
            autocapitalize="characters"
            spellcheck={false}
            maxlength={CODE_LENGTH}
            aria-describedby="error"
            required
          />
          <button type="submit" id="submit">
            Continue
          </button>
          <p class="error" id="error" role="alert" aria-live="polite"></p>
        </form>
      </main>
      <script dangerouslySetInnerHTML={{ __html: script }}></script>
    </body>
  </html>
);
