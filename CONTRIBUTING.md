# Contributing to Kanisync

Thank you for considering contributing to Kanisync. Contributions such as bug reports, fixes, documentation improvements, and new features are welcome.

Kanisync is a KOReader plugin that synchronizes reading progress with AniList and MyAnimeList. The repository also contains a separate OAuth bridge used for account authorization.

## Getting started

### Clone the repository

Clone the repository with its submodules:

```bash
git clone --recurse-submodules https://github.com/Saterz/kanisync.koplugin.git
cd kanisync.koplugin
```

The submodules are needed for the repository's KOReader development setup.

### Project structure

- `src/` contains the KOReader plugin's Lua source code.
- `oauth-bridge/` contains the OAuth bridge, implemented in TypeScript for Cloudflare Workers.
- `scripts/` contains development and packaging scripts.

## Development

### Lua plugin

The plugin is written in Lua and runs in KOReader's Lua environment. Keep changes compatible with the Lua/LuaJIT environment supported by KOReader and follow the conventions used in the surrounding code.

Run the Lua static analysis checks from the repository root:

```bash
bash scripts/check.sh
```

### OAuth bridge

The OAuth bridge is a separate TypeScript project. Install its dependencies and start the local development server:

```bash
cd oauth-bridge
npm install
npm run dev
```

The development server is available at `http://localhost:5173/` by default. The Vite-based development setup supports hot reload.

Other useful commands, run from `oauth-bridge/`, are:

```bash
npm run build
npm run typecheck
```

- `npm run build` builds the Worker project.
- `npm run typecheck` generates the Cloudflare Worker types and runs the TypeScript compiler.

Use the local development environment when testing OAuth bridge changes. Do not commit local environment files or secrets.

## Tests and validation

Writing tests is expected when contributing code.

- New functionality should include appropriate unit tests.
- Bug fixes should include regression tests whenever possible.
- Keep tests focused on the behavior being introduced or corrected.

Run the relevant checks before opening a pull request:

- For Lua changes, run `bash scripts/check.sh`.
- For OAuth bridge changes, run `npm run build` and `npm run typecheck` from `oauth-bridge/`.
- Test the affected functionality in KOReader or against the local OAuth bridge when practical.

The repository does not currently provide a dedicated unit-test command, so include the test setup and instructions with any contribution that introduces a new test suite.

## Coding guidelines

- Keep changes focused and avoid unrelated refactoring.
- Follow the existing code style and naming conventions.
- Prefer clear, maintainable code over unnecessary abstraction.
- Handle invalid input and external service failures gracefully.
- Preserve compatibility with the KOReader environments supported by the project.
- Update documentation when behavior, configuration, or setup instructions change.

### OAuth and security

The OAuth bridge handles sensitive authorization data. In particular:

- Never commit access tokens, refresh tokens, polling secrets, API credentials, or other secrets.
- Do not expose credentials or authorization data in logs, error messages, or client-visible responses.
- Validate data received from external services and clients.
- Preserve session isolation and the authorization checks associated with each session.
- Keep secrets in the appropriate local or Cloudflare environment configuration.

If you discover a security issue, do not disclose it in a public issue. Contact the maintainer privately instead.

## Commit messages

Use a Conventional Commits-style prefix in commit messages:

- `feat:` for a new feature.
- `fix:` for a bug fix.
- `docs:` for documentation changes.
- `refactor:` for code restructuring without a behavior change.
- `test:` for test-related changes.
- `chore:` for maintenance tasks.
- `perf:` for performance improvements.
- `style:` for formatting-only changes.
- `build:` for build-system or dependency changes.
- `ci:` for continuous-integration changes.

A scope may be included when it adds useful context:

```text
feat(oauth): add MyAnimeList authorization
fix(sync): handle missing list entries
docs: clarify local development setup
```

## Packaging

Run `bash scripts/package.sh` from the repository root to package the plugin into a ZIP archive.

## Pull requests

Before submitting a pull request:

1. Make sure your changes are limited to the intended functionality.
2. Run the relevant validation commands.
3. Add or update tests where appropriate.
4. Update documentation if needed.
5. Use a clear title and describe the motivation, implementation, and any relevant testing in the pull request description.

If your change affects the OAuth flow, explain which provider and parts of the flow are affected, without including credentials or other sensitive data.

Thank you for helping improve Kanisync.
