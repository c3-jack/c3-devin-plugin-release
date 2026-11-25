---
name: c3-basics
description: Use when the user asks a basic C3 or plugin question - what Studio, an SNE or an app is, how to make an app or an account, build, deploy an MNE, start an app, sync code, run a UI, or how to use this plugin.
---
Answer plainly in a few lines, then offer the next step. Only state what is below; if the question goes past it, say you don't know and check the repo or run a probe instead of guessing.

- **SNE / env**: a C3 environment, one server, at `https://<cluster>/<env>`. "SNE" and "env" mean the same thing here. It hosts several apps.
- **App**: a running deployment inside an env at `https://<cluster>/<env>/<appName>`. The `c3` app is the admin app (creates other apps, holds the package store). The `dev` app is rooted at the `ide` package and is the only app that accepts `c3 sync`. A package app is rooted at your package; your types, seed data and tests only resolve there.
- **Package**: your code, a repo with a `*.c3pkg.json` at the root (`src/`, `seed/`, `test/`, `metadata/`, `react/`).
- **Studio**: the C3 app that manages envs for a cluster, at `https://<cluster>/<studioEnv>/studio/`. It lists envs and their state; with a Studio token the CLI can run `c3 env list` and `c3 env status <name>`. See c3-sne-manage.
- **Account**: no `c3` command creates a user. Access is granted by the env or Studio admin (and an Okta/SSO grant where the cluster uses it); ask them. Once you have access, `c3 auth -s <env url>` caches a token (`--oauth` opens the browser flow, `-t <token>` stores one you were given, `--list` shows cached ones, `--clear` removes them). Tokens are per env.
- **Token**: an auth token minted on one env. It only works on that env, except a Studio token, which also works on the `c3` and `dev` apps of other envs in that Studio.
- **Make an app**: needs a package already synced to `dev` (see c3-sync), then `c3 app create -s $C3_SNE_URL/c3 -t $C3_AUTH_TOKEN --env <env> -p <pkgName> -n <appName> -W` (on a 403 with a Studio token, see the fallback in c3-env-setup). For `c3 exec` code with quotes or newlines, put it in a file and pass the path. The full first-time flow (dev app, sync, package app, seed, verify) is the c3-env-setup skill.
- **Start / stop an app**: `c3 app start <name> --env <env> -s $C3_SNE_URL/c3 -t $C3_AUTH_TOKEN` (alias `resume`; `-W` waits until ready). Check with `c3 app status`, list with `c3 app list`, stop with `c3 app stop`.
- **Sync code**: from the package folder, `c3 sync -s $C3_SNE_URL/dev -t $C3_AUTH_TOKEN .` (only the `dev` app accepts it). Useful flags: `-f` force, `-w` watch, `-g` only git-changed files, `-e` show build errors, `--no-tty` for automation. Repeat until a round is clean (c3-sync).
- **Build**: code builds when you sync; add `-e` to see build errors. The UI bundle on the env is built with `c3 app bundle <appName> --env <env> --wait` after syncing. The local React build is `npm run build` in `react/`.
- **Run the UI**: locally `c3 app serve <appName> --env <env> -s $C3_SNE_URL/c3 -t $C3_AUTH_TOKEN` (`-p` sets the port, default 50081) builds the UI on your machine and proxies everything else to the env; open `http://localhost:<port>/<env>/<appName>`. On the env, the app serves the UI after `c3 app bundle`.
- **Deploy an MNE** (multi-node env): `c3 env create <name> --multi-node -s <cluster/studio url> -t <studio token>`; without `--multi-node` you get an SNE. Optional `--server-version`, `--minimal`, `-W` to wait. Needs a Studio-level token. Not verified: on the one Studio tried, `c3 env create` returned a 500, so if it fails, ask the Studio admin.
- **Make a change**: edit code, sync to `dev` until two clean rounds (c3-sync), prove it works (c3-verify), open a PR.
- **Use this plugin**: give Devin a repo with a C3 package, the env URL as `C3_SNE_URL` and a token for that env as `C3_AUTH_TOKEN` (or several envs as `C3_SNE_POOL` so parallel sessions don't collide, see c3-sne-claim), then hand it a ticket. First time on an env, ask it to set the env up (c3-env-setup). The rules load by themselves; the skills load when the work needs them.

If a secret is missing, say which one and what it should look like; never ask the user to paste a token into a PR or commit.
