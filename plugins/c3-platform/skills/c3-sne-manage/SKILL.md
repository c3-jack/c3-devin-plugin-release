---
name: c3-sne-manage
description: Use only when asked to list, check, start, stop, create or terminate SNEs with a Studio token; never touches an env this session did not create.
---
Inputs: $C3_STUDIO_URL, the Studio app (`https://<cluster>/<studioEnv>/studio/`, not an env's URL), and a Studio token in $C3_STUDIO_TOKEN, or $C3_AUTH_TOKEN if that's a Studio token. If either is missing, stop and ask; to mint one, run `c3 auth --oauth -s $C3_STUDIO_URL` on a machine with a browser, or ask the Studio admin. Treat the token as admin: use it only for these commands, never print it, never paste it into a PR, commit or log. T below means `-t <that token>`.

Verified on 8.11 (CLI 0.4.0):
- List envs: `c3 env list -s $C3_STUDIO_URL T`. State of one: `c3 env status <name> -s $C3_STUDIO_URL T`.
- The same Studio token authenticates against the `c3` and `dev` apps of other envs in that Studio (`c3 exec -s https://<cluster>/<env>/c3 T '"ok " + C3.app().name'` prints `ok c3`), so a pool can share one token. `c3 sync` to `dev` accepts it too (verified, 33-file package); if it ever says `Authentication required`, the entry needs its own env token.

Not verified, treat as best effort:
- Create: `c3 env create <name> -s $C3_STUDIO_URL T -W`, then `c3 env status <name> ...` until RUNNING (a fresh env takes many minutes). On one Studio this returned `StudioCluster.startEnv failed with status 500 ... AppId.fromClusterEnvApp ... is null` on every attempt (4 tries, different names, labels and `--server-version`). If you get that error, stop and report it verbatim; don't loop. Name envs `devin-<ticket>-<4 hex>`, never reuse a name (a terminated name isn't freed right away), and never create more envs than the task allows.
- Terminate: `c3 env terminate <name> -s $C3_STUDIO_URL T`, only for an env this session created and whose name starts with `devin-`. It reports success at once but frees the name slowly. Never terminate, stop or upgrade an env you didn't create, and never one that is in $C3_SNE_POOL or claimed by another session (see c3-sne-claim).

Refuse production envs. Check quota before creating: Studio users are limited in apps and envs, so if `c3 env list` already shows the limit, report it instead of creating.
