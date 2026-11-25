---
name: c3-sne-claim
description: Use first, when $C3_SNE_POOL is set, to claim one free SNE for this session so parallel sessions never share an env; release it at the end.
---
Parallel sessions each work one ticket on their own SNE. $C3_SNE_POOL is a JSON list like `[{"url":"https://<cluster>/<envA>"},{"url":"https://<cluster>/<envB>","token":"<token>"}]`; an entry's `token` defaults to $C3_AUTH_TOKEN. If $C3_SNE_POOL is unset, skip this skill: $C3_SNE_URL and $C3_AUTH_TOKEN are the one env and nothing is claimed. Never echo $C3_SNE_POOL or a token.

A claim is a git ref `c3-sne-claim/<env>` on `$C3_SNE_LOCK_REPO` (a git URL; default `origin`). Creating a ref is atomic, so only one session gets an env. Sessions on different repos sharing one pool must set the same `C3_SNE_LOCK_REPO`. Run all of it through one script so no step depends on shell state.

Setup, once per session: write the script below to `$(git rev-parse --git-dir)/c3-sne.sh` exactly as given (any directory inside the repo works). Call it as `bash "$(git rev-parse --git-dir)/c3-sne.sh" <command>`, always with `bash`, from any shell.

- `claim`: take one free env, or exit 1 with "no free SNE" (stop and report; don't wait or use an env you didn't claim). Does nothing if this session already holds one. Skips production-looking names (anything with "prod") and invalid names. A claim older than 4 hours is taken over. Any other git error (auth, network, branch rules) exits 3 with the git message: stop and report it verbatim, it is not "busy".
- `run <cmd...>`: renews the claim, sets `C3_SNE_URL` and `C3_AUTH_TOKEN` for the claimed env and runs the command. Use it for every command that needs the env, with the command in single quotes so the variables expand inside it: `bash "$(git rev-parse --git-dir)/c3-sne.sh" run bash -c 'c3 exec -s $C3_SNE_URL/c3 -t $C3_AUTH_TOKEN ...'`. The token never appears in your shell or output. The claimed env counts as the env the task names for c3-sync's checks. If renew reports the claim was lost, stop and report it.
- `status`: prints the claimed env and url.
- `release`: give the env back. Do it when the PR is open and on any failure or stop. A release that finds the claim already gone is fine.

Probe the claimed env as in c3-env-setup step 1 before first use. If a session dies, its claim frees itself after 4 hours, or delete it with `git push <lock repo> --delete c3-sne-claim/<env>`. Claim refs are branches: never part of a PR, and CI that runs on every push needs `c3-sne-claim/**` excluded.

```bash
#!/usr/bin/env bash
set -u
G=$(git rev-parse --git-dir) || exit 2
S="$G/c3-sne-claim"
R="${C3_SNE_LOCK_REPO:-origin}"
EMPTY=4b825dc642cb6eb9a060e54bf8d69288fbee4904
TTL=14400
mk() { env -u GIT_COMMITTER_DATE -u GIT_AUTHOR_DATE git -c user.name=devin -c user.email=devin@users.noreply.github.com commit-tree ${2:+-p "$2"} -m "claim $1 $(date -u +%FT%TZ) $(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')" "$EMPTY"; }
pool() { python3 -c '
import json, os
for e in json.loads(os.environ["C3_SNE_POOL"]):
    u = e["url"].rstrip("/")
    for s in ("/dev", "/c3"):
        if u.endswith(s): u = u[: -len(s)]
    print(u + "\t" + (e.get("token") or os.environ.get("C3_AUTH_TOKEN", "")))
' 2>/dev/null; }
state() { E=$(sed -n 1p "$S"); CUR=$(sed -n 2p "$S"); URL=$(sed -n 3p "$S"); REF="refs/heads/c3-sne-claim/$E"; }
adopt() {
  [ -f "$S.pending" ] || return 0
  p=$(cat "$S.pending"); t=$(git ls-remote "$R" "$REF") || return 0
  [ "$(printf '%s' "$t" | cut -f1)" = "$p" ] && { write "$E" "$p" "$URL"; CUR=$p; }
  rm -f "$S.pending"
}
write() { printf '%s\n%s\n%s\n' "$1" "$2" "$3" > "$S.$$" && mv "$S.$$" "$S"; }
lock() {
  i=0; until mkdir "$S.lock" 2>/dev/null; do
    [ -n "$(find "$S.lock" -mmin +2 2>/dev/null)" ] && rmdir "$S.lock" 2>/dev/null
    i=$((i+1)); [ "$i" -gt 150 ] && { echo "claim lock stuck: $S.lock" >&2; exit 3; }
    sleep 0.2
  done
  trap 'rmdir "$S.lock" 2>/dev/null' EXIT
}
unlock() { rmdir "$S.lock" 2>/dev/null; trap - EXIT; }
fetch() { git fetch -q "$R" '+refs/heads/c3-sne-claim/*:refs/remotes/c3claims/*'; }
case "${1:-}" in
claim)
  if [ -f "$S" ]; then
    lock
    [ -f "$S" ] && {
      state; adopt
      rem=$(git ls-remote "$R" "$REF") || { echo "cannot reach $R to check the existing claim" >&2; exit 3; }
      [ "$(printf '%s' "$rem" | cut -f1)" = "$CUR" ] && { echo "already holding $E"; exit 0; }
      rm -f "$S" "$S.pending"
    }
    unlock
  fi
  fetch || { echo "fetch failed" >&2; exit 3; }
  plist=$(pool) && [ -n "$plist" ] || { echo "C3_SNE_POOL is unset, empty or not valid JSON with url entries" >&2; exit 3; }
  names=""
  while IFS=$'\t' read -r u _; do
    E=${u##*/}; names="$names $E"; REF="refs/heads/c3-sne-claim/$E"
    case "$E" in *[Pp][Rr][Oo][Dd]*) continue;; esac
    git check-ref-format "$REF" || continue
    c=$(mk "$E")
    out=$(git push -q --no-verify "$R" "${c}:${REF}" 2>&1) && { write "$E" "$c" "$u"; echo "claimed $E"; exit 0; }
    case "$out" in
    *"already exists"*|*"cannot lock ref"*|*"failed to update ref"*|*"[rejected]"*|*non-fast-forward*|*"fetch first"*)
      old=$(git rev-parse -q --verify "refs/remotes/c3claims/$E") || continue
      age=$(( $(date +%s) - $(git log -1 --format=%ct "$old") ))
      [ "$age" -gt "$TTL" ] || continue
      c2=$(mk "$E" "$old")
      out2=$(git push -q --no-verify "$R" --force-with-lease="${REF}:${old}" "${c2}:${REF}" 2>&1) \
        && { write "$E" "$c2" "$u"; echo "claimed $E (took over a stale claim)"; exit 0; }
      case "$out2" in
      *"stale info"*|*"already exists"*|*"cannot lock ref"*|*"failed to update ref"*|*"[rejected]"*) continue;;
      *) echo "$out2" >&2; exit 3;;
      esac;;
    *) echo "$out" >&2; exit 3;;
    esac
  done <<EOF2
$plist
EOF2
  echo "no free SNE; pool:$names"; exit 1;;
renew)
  [ -f "$S" ] || { echo "no claim" >&2; exit 1; }
  lock
  [ -f "$S" ] || { echo "claim on this session was released" >&2; exit 1; }
  if [ "${2:-}" = soft ] && [ -n "$(find "$S" -mmin -60 2>/dev/null)" ]; then exit 0; fi
  state; adopt; n=$(mk "$E" "$CUR")
  echo "$n" > "$S.pending"
  out=$(git push -q --no-verify "$R" --force-with-lease="${REF}:${CUR}" "${n}:${REF}" 2>&1) \
    && { write "$E" "$n" "$URL"; rm -f "$S.pending"; echo "renewed $E"; exit 0; }
  rem=$(git ls-remote "$R" "$REF") || { echo "cannot reach $R to renew the claim; the claim is kept" >&2; exit 3; }
  r=$(printf '%s' "$rem" | cut -f1)
  [ "$r" = "$n" ] && { write "$E" "$n" "$URL"; rm -f "$S.pending"; echo "renewed $E"; exit 0; }
  [ "$r" = "$CUR" ] && { echo "$out" >&2; echo "renew push failed; the claim is kept" >&2; exit 3; }
  rm -f "$S" "$S.pending"; echo "claim on $E was lost; stop and report" >&2; exit 1;;
release)
  [ -f "$S" ] || { echo "no claim"; exit 0; }
  lock
  [ -f "$S" ] || { echo "no claim"; exit 0; }
  state; adopt
  out=$(git push -q --no-verify "$R" --force-with-lease="${REF}:${CUR}" --delete "$REF" 2>&1) && { rm -f "$S" "$S.pending"; echo "released $E"; exit 0; }
  rem=$(git ls-remote "$R" "$REF") || { echo "cannot reach $R to release $E; the claim is kept" >&2; exit 3; }
  [ "$(printf '%s' "$rem" | cut -f1)" = "$CUR" ] && { echo "$out" >&2; echo "release failed; $E is still claimed" >&2; exit 3; }
  rm -f "$S" "$S.pending"; echo "$E was no longer ours; left alone";;
status)
  [ -f "$S" ] && { state; echo "$E $URL"; } || { echo "no claim"; exit 1; };;
run)
  shift
  [ -f "$S" ] || { echo "no claim; run claim first" >&2; exit 1; }
  bash "$0" renew soft >/dev/null || exit 1
  state
  tok=$(pool | while IFS=$'\t' read -r u t; do [ "$u" = "$URL" ] && { printf '%s' "$t"; break; }; done)
  [ -n "$tok" ] || { echo "no token for $E: set the pool entry's token or C3_AUTH_TOKEN" >&2; exit 3; }
  C3_SNE_URL="$URL" C3_AUTH_TOKEN="$tok" exec "$@";;
*) echo "usage: claim | renew | release | status | run <cmd...>" >&2; exit 2;;
esac
```
