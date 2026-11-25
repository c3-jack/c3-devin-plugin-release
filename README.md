# c3-devin-plugin-release

C3 platform coding setup for Devin: an always-on core rule, path-scoped rules, and C3 skills (backend, crud, frontend, testing, type generation, ingestion, sync, verify, snippets). No MCP servers needed; everything runs through the `c3` CLI.

## Quick start (just want to use it)

New to C3 envs? Read [TUTORIAL.md](TUTORIAL.md) first: how an env is laid out, which secrets Devin needs, and the ticket-to-PR loop.

1. Download `c3-platform.zip` from the [latest release](https://github.com/c3-jack/c3-devin-plugin-release/releases/latest).
2. In Devin: Customize -> Plugins -> Upload .zip, personal scope. To upgrade, delete the old C3 Platform plugin first; Devin rejects a re-upload with the same name.
3. Use Devin local (CLI/Desktop on your laptop) for C3 repos and for clusters behind VPN/Okta, and install the c3 CLI on your machine first; Devin local runs `c3` from your laptop. Devin cloud only works for internet-reachable envs and repos your org has granted it.
4. Start a session on a repo with a C3 package and give it a ticket as usual. The rules and skills load on their own.

No C3 account is needed for the plugin itself. Without one, Devin writes the code but can't sync or run tests. To have it verify its work, give it the URL and an auth token for one of your own dev envs, either in the prompt or as secrets `C3_SNE_URL` (e.g. `https://<cluster>/<env>`) and `C3_AUTH_TOKEN`. The env has to be reachable from the public internet. With a server Devin runs its own tests and catches wrong API names before opening the PR.

Devin CLI/Desktop: `devin plugins install` from this repo works with your own git credentials. "From repository" in Devin web won't resolve while the repo is on a personal account; use the zip.

Everything below is for admins setting it up org-wide.

Layout:
- `plugins/c3-platform/` - the plugin (rules/, skills/, .devin-plugin/plugin.json). Source of truth.
- `plugins/c3-guard/` - optional hook that gates `gh pr create` / `git push` on build + lint.
- `blueprint/organization.yaml` - org blueprint that installs the pinned, checksummed c3 CLI.
- `.devin-plugin/plugin.json` - repo-level manifest (c3-platform required, c3-guard optional).

Install

Primary: git marketplace.
- The repo-root `.devin-plugin/plugin.json` lists `c3-platform` under `requiredPlugins` and `c3-guard` under `optionalPlugins`, each as `{ "source": "git-subdir", "url": ..., "path": "plugins/<name>" }`.
- Pin each entry to a commit by adding `"sha": "<full commit sha>"` so a push to the default branch never changes what orgs run. Bump the sha deliberately per release.
- The `url` currently points at a personal GitHub repo (`c3-jack/c3-devin-plugin-release`). Move the repo to a C3-owned GitHub org and update both `url` fields before rollout.
- Private repo: in each Devin org, grant the Git integration access to the repo (Settings > Repositories). Without that grant the plugin does not resolve for that org.

Fallback: zip upload.
- `./scripts/build-zip.sh` writes `dist/c3-platform.zip` and `dist/SHA256SUMS` (reproducible: sorted file list, fixed mtimes, UTC). Needs `jq` and `zip`.
- Devin -> Customize -> Plugins -> Upload .zip. Devin rejects a re-upload with the same name; delete the old one first. The zip carries `c3-platform` only, not `c3-guard`.

Secrets (org level): `C3_SNE_URL` (e.g. `https://<cluster>/<env>`) and `C3_AUTH_TOKEN`.

For several sessions at once, add `C3_SNE_POOL` instead (JSON list of `{"url": "https://<cluster>/<env>", "token": "..."}`, `token` optional and defaulting to `C3_AUTH_TOKEN`). Each session claims one free env (c3-sne-claim). Optional `C3_STUDIO_URL` and `C3_STUDIO_TOKEN` enable c3-sne-manage. See TUTORIAL.md section 8.

Basic questions (what is Studio, how do I make an app, start it, sync, build, run the UI, deploy an MNE, get an account) are answered by the c3-basics skill, no repo or env needed. `scripts/test-claim.sh` tests the claim script.

Admin runbook:
1. Move/confirm the repo is in a C3-owned org, set the pinned `sha` in `.devin-plugin/plugin.json`, and grant each Devin org access under Settings > Repositories.
2. Add the plugin (Customize -> Plugins -> From repository, or upload the zip).
3. Paste `blueprint/organization.yaml` into the org blueprint; optionally set `C3_CLI_URL` and `C3_CLI_SHA256` (see below).
4. Add `C3_SNE_URL` and `C3_AUTH_TOKEN` as org secrets, then start a session in a C3 repo and check that `c3 --version` runs and the rules/skills load.

c3-guard behavior (`plugins/c3-guard/hooks.json`, PreToolUse on Bash):
- It parses the command (quotes respected, `git -C <dir>` / `git -c k=v` stripped, whitespace collapsed, `;` `&&` `||` `|` split, `bash -c`/`eval` payloads followed 3 levels deep). It only acts when `git push`, `gh pr create`, or a non-GET `gh api .../pulls` is the actual command, not text inside an `echo` or a commit message. `$(...)` inside double quotes is not inspected.
- `git push` with `--force`, `-f` (including combined flags such as `-fu`) or a `+refspec` is blocked with exit 2. `--force-with-lease` is allowed.
- Otherwise it finds the package root (the nearest directory at or above the working dir, or the `-C` dir, containing `*.c3pkg.json`; if none, it searches up to 3 levels down) and requires `react/package.json` or `ui/react/package.json` at that root (the scaffold writes `ui/react/`), then runs `npm run build && npm run lint` there and blocks (exit 2) on failure. Other layouts are not gated.
- No `*.c3pkg.json` found: not a C3 repo, the hook allows. Package root without `react/` and no other `react/package.json` nearby: backend-only, allowed (a note goes to stderr). Package root without `react/` but a `react/package.json` elsewhere nearby: blocked with a message, so a misplaced frontend is not silently skipped.
- Hook stdin is assumed to be JSON with `.tool_input.command` (falls back to the raw input if not). The hook needs `jq`, `awk`, `find`, `npm` on the VM; without `jq` it fails closed (exit 2, "jq required").
- Also matched: wrappers (`sudo`, `env` incl. `env -i`, `xargs`, `nice`, `command`, ...), path-qualified binaries (`/usr/bin/git`), `gh --repo/-R <r> pr create`, and `gh api` calls mentioning `createPullRequest` (GraphQL).
- Best-effort, not a security boundary. Known gaps: `$(...)` in double quotes, command substitution output used as the command, aliases/shell functions, scripts that run git internally (`make push`), `git` invoked via other tools, GitHub API clients other than `gh`, and anything built at runtime from variables. Treat it as a guardrail against accidents.

Distribute (pick by who gets it):
- Anyone with the Devin CLI and read access to the repo: `devin plugins install c3-jack/c3-devin-plugin-release` (installs c3-team-starter and auto-installs c3-platform; add `#plugins/c3-guard` for the guard). `devin plugins update` pulls new versions. Devin Cloud sessions only see it if Devin has git access to the repo; while the repo is private, the CLI warns "not synced to your personal plugins".
- Anyone without repo access (customers): send `c3-platform.zip` from the latest GitHub release (check it against `SHA256SUMS`), then Devin -> Customize -> Plugins -> Upload .zip. Delete an older upload of the same name first.
- Whole org: upload the zip at org scope and paste `blueprint/organization.yaml` into the org blueprint.

What it depends on:
- A C3 env reachable from Devin's VMs over the public internet (IP-restricted clusters won't work). In an org with a locked-down egress proxy, an admin must allowlist the cluster host (`<cluster>`, port 443, plus the Studio host if c3-sne-manage is used); otherwise connections are accepted then closed. Check with `curl -sS -o /dev/null -w "%{http_code}" https://<cluster>/<env>/c3` from a session: a 3-digit code means reachable; "connection reset/closed" means the egress proxy; a timeout means a cluster-side IP allowlist. A token that can sync to its `dev` app and write the package store from its `c3` app.
- The c3 CLI binary (linux-x86_64 only). Default download is a third-party GitHub release repo (v0.3.7, pinned sha256 in the blueprint). Set `C3_CLI_URL` to a mirror you control; the mirror must serve the identical tarball, otherwise also set `C3_CLI_SHA256` to the mirror's checksum. Whoever sets the URL also sets the sha. The sha256 is checked either way, in the blueprint and in the c3-sync skill fallback install (both honor `C3_CLI_SHA256`).

TODO before external distribution: mirror the c3 CLI and this repo to a C3-owned org (the CLI default and the plugin `url` fields currently point at personal GitHub accounts).
- Platform-version specifics: the testtools dependency is pinned to the server's MAJOR.MINOR (8.11 here). Recheck on other versions.

Skill descriptions must be single-line in frontmatter; Devin parses YAML block scalars as empty.

`skills/c3-snippets/` is a SKILL.md index plus small topic files; each is read on demand, keep each under 8 KB.

Unconfirmed (not verified against Devin; do not rely on these until tested):
- Whether plugins are available on dedicated or federal Devin deployments.
- Whether one enterprise account covers all target orgs, or each org/account needs its own install.
- The exact `sha` field name in the git-subdir entry, and the stdin shape Devin passes to hooks (both taken from research notes, not run).
- The account-managed-plugins API is undocumented; nothing here depends on it.
