---
name: c3-env-setup
description: "Use only for a new or empty C3 env (SNE): create the dev and package apps, first sync, load requested seed, confirm it works."
---

If $C3_SNE_POOL is set, follow c3-sne-claim: claim once, then run every command that needs the env through its `run` wrapper, which sets $C3_SNE_URL and $C3_AUTH_TOKEN for the claimed env. Inputs: $C3_SNE_URL (`https://<cluster>/<env>`; the env name is the last path segment) and $C3_AUTH_TOKEN. Never print the token, and use it only on the reserved SNE (see c3-sync); refuse a production env. T below means `-t $C3_AUTH_TOKEN`.

1. Probe before doing anything: `c3 exec -s $C3_SNE_URL/c3 T '"ok " + C3.app().name'`. Read the result:
   - `ok c3`: go on.
   - `Authentication required`: tokens are minted per environment, and this one isn't for this env. Stop and ask for a token minted on this env. You can't create one from outside it.
   - 503, or the env shows Starting/Stopped: it's hibernated or still starting. Wait a few minutes and probe again; if it's still down after ~15 minutes, report it.
2. See what exists: `c3 app list -s $C3_SNE_URL/c3 T --env <env>`.
3. Sync target: if there's no `dev` app, create it (rooted at `ide`, which is what accepts syncs): `c3 app create -s $C3_SNE_URL/c3 T --env <env> -p ide -n dev -W`. If `c3 app create` returns 403 (a Studio token can't use it), start the app from the `c3` app instead: `c3 exec -s $C3_SNE_URL/c3 -t $C3_AUTH_TOKEN <file.js>` where the file holds `C3.app().env().startApp({name:'<appName>',rootPkg:'<pkgName>'}).name` (a file path avoids quoting trouble), then probe `$C3_SNE_URL/<appName>` until it answers. Verified with a Studio token.
4. Sync the package to `dev` with the c3-sync skill until two consecutive rounds show no build errors. The package must be in the store before an app can be rooted at it.
5. Package app: if none exists, create one rooted at the package (name it after the package's purpose, or whatever the task says): `c3 app create -s $C3_SNE_URL/c3 T --env <env> -p <pkgName> -n <appName> -W`. Same 403 fallback as above. Package types, seed data and tests only resolve on this app, not on `dev`.
6. If the package has seed files, load them on the package app (always, unconditionally). Syncing never reloads seed into an existing app, so do this after every seed change: `c3 exec -s $C3_SNE_URL/<appName> T 'Pkg.upsertAllSeed(); "seeded"'`.
7. Prove it: for every seeded type, `C3.type("<FullTypeName>").fetchCount()` on the package app must equal the number of objects in its seed JSON file. Run the tests as in the c3-verify skill.
8. Report the app URLs (`$C3_SNE_URL/<appName>`), per-type counts (file vs env), test results and anything that failed.

Infra failures that are not code problems; stop and report them instead of changing code:
- `Cannot get a database connection ... refused` from the dev or package app while the `c3` app answers: the env's node can't reach its database. App stop/start doesn't fix it. A fresh env is the usual way out.
- A sync round that finishes in seconds: read the log tail. `Ide.writeEncodedContents failed with status 500` means nothing uploaded, so the round doesn't count as clean.
