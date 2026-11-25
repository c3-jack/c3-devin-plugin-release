# Develop on C3 with Devin: step by step

Read this once, then hand Devin tickets. It covers how a C3 environment is laid out, what Devin needs from you, and how a change goes from code to a verified PR.

## 1. How a C3 env works (the 2-minute version)

An env here is an SNE (single node env) at `https://<cluster>/<env>`. It hosts several apps, each at `https://<cluster>/<env>/<appName>`:

- `c3`: the admin app. App creation, app start/stop, and the package store live here.
- `dev`: an app rooted at the `ide` package. It's the only app that accepts `c3 sync`, so code always goes here first.
- a package app: an app rooted at your package (for example `staffing` rooted at `c3DevinBenchmark`). Your types, seed data and tests only resolve here. Tests run here, never on `dev`, where TestRunner silently finds 0 tests.

Your package is a repo with a `*.c3pkg.json` at the root: `src/` (types and backend code), `seed/`, `test/`, `metadata/` (roles and other config), and `react/` for the UI.

The loop is: edit code, sync it to `dev`, fix build errors, load seed on the package app, run tests on the package app, open the PR.

## 2. What you give Devin (secrets)

Two, and nothing else is required:

| Secret | Value |
|---|---|
| `C3_SNE_URL` | `https://<cluster>/<env>`, no trailing app name |
| `C3_AUTH_TOKEN` | an auth token minted on that same env |

- Tokens are minted per env. A token from another env fails with `Authentication required`. You can't create one from outside the env, so get it from whoever owns the env, or mint it from inside the env.
- Use a dev env. The skills refuse a production env.
- The env must be reachable from the public internet for Devin cloud. For VPN/Okta clusters use Devin CLI/Desktop on your laptop with the `c3` CLI installed.
- Put them in Devin as secrets, or paste them in the prompt for a one-off. Don't commit them. The skills never write the token to files, commits, PR text or logs.
- Optional: `C3_CLI_URL` and `C3_CLI_SHA256` if you host your own `c3` CLI mirror (see README).
- Devin also needs access to your repo (Devin Settings -> Repositories / GitHub integration).

Turn Devin Memory off for benchmark runs, so earlier sessions can't leak into this one.

## 3. First time on a new env

Ask Devin:

> Set up the C3 env for this package so it's ready for development. Don't change code, don't open a PR. Report the app URLs, per-type seed counts (file vs env), test results, and anything that failed.

The `c3-env-setup` skill then:

1. Probes the env: `c3 exec -s $C3_SNE_URL/c3 -t $C3_AUTH_TOKEN '"ok " + C3.app().name'` must print `ok c3`.
2. Creates the `dev` app (rooted at `ide`) if it doesn't exist.
3. Syncs the package to `dev` until two rounds in a row show no build errors.
4. Creates the package app rooted at your package.
5. Loads seed with `Pkg.upsertAllSeed()` (sync never reloads seed into an existing app).
6. Checks that `fetchCount()` per seeded type equals the objects in each seed file.

A fresh env can show `Missing TypeMeta` warnings on Role files in the first rounds. They clear on later rounds.

## 4. Giving Devin a ticket

Start a session on the repo, say which env and package app to use, and give the ticket. Example:

> In `<repo>`, branch from `<base>` and open one PR against `<base>`. Add a seniority field to employees (Junior, Mid, Senior, Principal) and show it as a filterable column on the Employees grid. Env: `$C3_SNE_URL`, package app `<appName>`.

What the plugin makes it do:

1. Follow the repo's existing patterns before inventing new ones (always-on `c3-core` rule plus path-scoped rules).
2. Sync with `c3 sync --no-tty -f -e -s $C3_SNE_URL/dev -t $C3_AUTH_TOKEN .` and fix every ERROR and WARNING until two consecutive rounds are clean.
3. Keep `npm run build` and `npm run lint` passing in `react/`.
4. Add tests. If it hits `TestApi is not defined`, it adds `"testtools": "<server MAJOR.MINOR>"` to the package's dependencies and re-syncs.
5. Run the tests on the package app, not `dev`.
6. Report evidence (counts, test totals) in the PR, and list what it didn't verify.

## 5. What to check on the PR

- Sync clean: two consecutive rounds, 0 errors.
- `npm run build` and `npm run lint` pass.
- Tests added, run on the server, and passing. A test that can't run (`TestApi is not defined`) means testtools is missing.
- No new `::*` wildcard role grants. Specific method grants only.
- New backend methods have a Role grant in the same PR.
- Rerunning a job doesn't duplicate rows (this is the most common miss).
- The PR body states what wasn't verified.

## 6. When it goes wrong

- `Authentication required`: wrong-env token. Mint one on this env.
- 503 or timeout on `$C3_SNE_URL/c3`: env is hibernated or starting. Wait up to ~15 minutes, then report.
- `This app cannot accept a sync`: you synced to the wrong app. Use `$C3_SNE_URL/dev`, creating it from `c3` if needed.
- An app shows UNREACHABLE: `c3 app start -s $C3_SNE_URL/c3 -t $C3_AUTH_TOKEN <appName>`, wait until `exec` answers, retry.
- A sync that finishes in seconds: check the log tail. `failed with status 500` or `Cannot get a database connection` is an env problem, not a clean round.
- `waitForSetup timed out` in tests: a queue is paused. Check `ChangeLogQueue.isPaused()` (also `SourceQueue`, `CalcFieldsQueue`, `ActionQueue`, `HierDenormQueue`, `NormalizationQueue`), `.resume()` it, re-run.
- Tests find 0 tests: you ran them on `dev`. Run them on the package app.

## 7. Several SNEs at once

To run N tickets in parallel, give Devin N dev envs and one secret:

| Secret | Value |
|---|---|
| `C3_SNE_POOL` | `[{"url":"https://<cluster>/<envA>"},{"url":"https://<cluster>/<envB>","token":"<envB token>"}]` |

- `token` is optional per entry and defaults to `C3_AUTH_TOKEN`. A Studio token also works on the `c3` and `dev` apps of the other envs in its Studio (verified on another env with `c3 exec` and a full `c3 sync` of a 33-file package; if a sync ever says `Authentication required`, give that entry its own env token).
- Each session runs the c3-sne-claim skill first. It writes a small bash script into the repo's git dir and uses it to claim one env: a git ref `c3-sne-claim/<env>`, which only one session can create, so two sessions never share an env. Every command that needs the env goes through the script's `run` wrapper, which sets the URL and token without printing them. The claim is renewed on each run, a claim older than 4 hours counts as abandoned and can be taken over, and the session releases it when it finishes or stops. If a session dies, delete the ref by hand with `git push <origin or C3_SNE_LOCK_REPO> --delete c3-sne-claim/<env>`.
- N sessions on a pool of fewer than N envs: the extra sessions stop with "no free SNE". They don't wait.
- Claim refs are branches in the repo (or in `C3_SNE_LOCK_REPO`, a git URL, if set). The session needs push access. They are never in a PR. If sessions on different repos share one pool, set the same `C3_SNE_LOCK_REPO` everywhere, otherwise they can't see each other's claims. Exclude `c3-sne-claim/**` from CI that runs on every push.
- Any git error other than "ref exists" (auth, network, branch rules) makes the session stop and show it; it doesn't read as "busy".
- With only `C3_SNE_URL` and `C3_AUTH_TOKEN` set, nothing changes: one env, no claim.

## 8. Studio token (list and manage envs)

Studio is the app that lists and creates envs, at `https://<cluster>/<studioEnv>/studio/`. Give Devin `C3_STUDIO_URL` (that URL) and `C3_STUDIO_TOKEN` and the c3-sne-manage skill can run `c3 env list` and `c3 env status`.

- Get a token: ask the Studio admin, or on a machine with a browser run `c3 auth --oauth -s <studio url>`, which caches one locally. The click path in the Studio UI isn't verified.
- It's an admin token. Put it in a secret scoped to you, not an org-wide one, and don't give it to sessions that don't need it.
- Verified: `c3 env list` and `c3 env status`. Not working: `c3 env create` returned `StudioCluster.startEnv failed with status 500` on every try on one Studio (4 tries, different names and versions), so don't rely on Devin creating envs yet. Terminate, stop and start are untested.
- Devin may only terminate envs it created itself, named `devin-*`, and never an env in the pool.

## 9. Basic questions Devin can answer

The c3-basics skill covers what an SNE/env, app, package, Studio and token are, how to make an account, make an app, start an app, sync, build, run the UI, deploy an MNE, make a change, and how to use the plugin. Ask Devin "what is Studio?" or "how do I run my UI?" and it answers from that skill.

## 10. Telling us what broke

Send the Devin session link, the ticket text, and which of the checks in section 5 failed. Compare against a no-plugin run of the same ticket if you can.
