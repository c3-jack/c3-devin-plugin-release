#!/usr/bin/env bash
set -u
# Tests the claim script embedded in c3-sne-claim/SKILL.md against a local bare repo.
here=$(cd "$(dirname "$0")/.." && pwd)
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
awk '/^```bash$/{f=1;next} /^```$/{f=0} f' "$here/plugins/c3-platform/skills/c3-sne-claim/SKILL.md" > "$d/c3-sne.sh"
fail=0; ok() { echo "PASS $1"; }; bad() { echo "FAIL $1"; fail=1; }
git init -q --bare "$d/o.git"
git init -q "$d/seed" && git -C "$d/seed" -c user.name=t -c user.email=t@t commit -q --allow-empty -m i
git -C "$d/seed" push -q "$d/o.git" HEAD:refs/heads/main
for i in 1 2 3 4 5; do git clone -q "$d/o.git" "$d/c$i"; mkdir -p "$d/c$i/react"; done
export C3_AUTH_TOKEN=default-tok
export C3_SNE_POOL='[{"url":"https://h/envA/"},{"url":"https://h/envB/dev","token":"tokB"},{"url":"https://h/prodX"}]'
sc() { (cd "$1" && shift && bash "$d/c3-sne.sh" "$@"); }
out=$(for i in 1 2 3; do sc "$d/c$i" claim 2>&1 & done; wait)
[ "$(echo "$out" | grep -c '^claimed')" = 2 ] && echo "$out" | grep -q 'no free SNE' && ok "3 sessions, 2 envs: 2 claim, 1 told no free SNE (prod skipped)" || bad "pool of 2: $out"
r=$(sc "$d/c1/react" claim 2>&1)
case "$r" in "already holding"*|"no free"*) ok "claim from subdir doesn't take a second env ($r)";; *) bad "subdir claim: $r";; esac
h=""; for i in 1 2 3; do [ -f "$d/c$i/.git/c3-sne-claim" ] && h="$h $i"; done
a=$(echo $h | cut -d' ' -f1); b=$(echo $h | cut -d' ' -f2)
u1=$(sc "$d/c$a/react" status); u2=$(sc "$d/c$b" status)
[ "$u1" != "$u2" ] && ok "holders have different envs: $u1 | $u2" || bad "same env: $u1 $u2"
t=$(sc "$d/c$b" run bash -c 'echo "$C3_SNE_URL $C3_AUTH_TOKEN"'); case "$t" in "https://h/envB tokB"|"https://h/envA default-tok") ok "run sets url and the right token ($(echo $t | cut -d' ' -f1))";; *) bad "run env: $t";; esac
t=$(cd "$d/c$b" && zsh -c "bash '$d/c3-sne.sh' run bash -c 'echo \$C3_SNE_URL'" 2>&1) && ok "works when called from zsh ($t)" || bad "zsh: $t"
sc "$d/c$a" release | grep -q released && ok "release" || bad release
sc "$d/c$a" release | grep -q "no claim" && ok "release twice is fine" || bad "release twice"
sc "$d/c4" claim | grep -q '^claimed' && ok "freed env is claimable" || bad "reclaim"
# stale takeover: backdate c4's claim
e4=$(sc "$d/c4" status | cut -d' ' -f1)
old=$(git -C "$d/c4" rev-parse HEAD)
oldc=$(GIT_AUTHOR_DATE="2020-01-01T00:00:00Z" GIT_COMMITTER_DATE="2020-01-01T00:00:00Z" git -C "$d/c4" -c user.name=t -c user.email=t@t commit-tree -m old 4b825dc642cb6eb9a060e54bf8d69288fbee4904)
cur=$(sed -n 2p "$d/c4/.git/c3-sne-claim")
git -C "$d/c4" push -q origin --force-with-lease="refs/heads/c3-sne-claim/$e4:$cur" "${oldc}:refs/heads/c3-sne-claim/$e4"
rm -f "$d/c4/.git/c3-sne-claim"
r=$(sc "$d/c5" claim 2>&1); case "$r" in *"took over"*) ok "takeover of a claim older than 4h";; *) bad "takeover: $r";; esac
# crashed holder renews after takeover: must report lost
git -C "$d/c4" -c user.name=t -c user.email=t@t commit -q --allow-empty -m x
printf '%s\n%s\nu\n' "$e4" "$oldc" > "$d/c4/.git/c3-sne-claim"
r=$(sc "$d/c4" renew 2>&1); echo "$r" | grep -q lost && ok "old holder learns its claim was lost" || bad "lost claim"
# worktree
git -C "$d/c1" worktree add -q "$d/wt" -b wt 2>/dev/null && { r=$(sc "$d/wt" claim 2>&1); case "$r" in claimed*|"no free"*) ok "works in a worktree ($r)";; *) bad "worktree: $r";; esac; }
# auth failure is not 'busy'
r=$(C3_SNE_LOCK_REPO=/nonexistent/repo.git sc "$d/c5" claim 2>&1); echo "$r" | grep -qi "free" && bad "bad lock repo read as busy: $r" || ok "bad lock repo is an error, not busy"
# round-3 regressions
git init -q --bare "$d/o2.git"; git -C "$d/seed" push -q "$d/o2.git" HEAD:refs/heads/main
git clone -q "$d/o2.git" "$d/p1"
export C3_SNE_POOL='[{"url":"https://h/envA"}]'
sc "$d/p1" claim | grep -q '^claimed' || bad "p1 claim"
touch -t 202001010000 "$d/p1/.git/c3-sne-claim"
pr=$(for i in 1 2 3 4 5 6; do sc "$d/p1" run bash -c 'echo "$C3_SNE_URL|$C3_AUTH_TOKEN"' 2>&1 & done; wait)
[ "$(echo "$pr" | grep -c '^https://h/envA|default-tok$')" = 6 ] && [ -f "$d/p1/.git/c3-sne-claim" ] && ok "6 parallel runs on one claim all succeed, state kept" || bad "parallel runs: $pr"
sc "$d/p1" release >/dev/null
printf '#!/bin/sh\necho "remote: blocked by rule" >&2\nexit 1\n' > "$d/o2.git/hooks/pre-receive"; chmod +x "$d/o2.git/hooks/pre-receive"
r=$(sc "$d/p1" claim 2>&1); rc=$?
[ "$rc" = 3 ] && ok "pre-receive rejection exits 3, not busy" || bad "hook reject rc=$rc: $r"
rm "$d/o2.git/hooks/pre-receive"
sc "$d/p1" claim | grep -q '^claimed' || bad "p1 reclaim"
r=$(C3_SNE_LOCK_REPO=/nonexistent/repo.git sc "$d/p1" claim 2>&1); rc=$?
[ "$rc" = 3 ] && [ -f "$d/p1/.git/c3-sne-claim" ] && ok "unreachable lock repo while holding: exit 3, state kept" || bad "holding+unreachable rc=$rc: $r"
git clone -q "$d/o2.git" "$d/p2"
for pv in "" "not json" "[]"; do
  r=$(C3_SNE_POOL="$pv" sc "$d/p2" claim 2>&1); rc=$?
  [ "$rc" = 3 ] && ok "bad pool '$pv' exits 3" || bad "bad pool '$pv' rc=$rc: $r"
done
r=$(env -u C3_SNE_POOL bash -c "cd '$d/p2' && bash '$d/c3-sne.sh' claim" 2>&1); [ $? = 3 ] && ok "unset pool exits 3" || bad "unset pool: $r"
sc "$d/p1" release >/dev/null
export C3_SNE_POOL='[{"url":"https://h/envA"}]'
r=$(env -u C3_AUTH_TOKEN bash -c "cd '$d/p1' && bash '$d/c3-sne.sh' claim >/dev/null && bash '$d/c3-sne.sh' run bash -c 'echo x'" 2>&1); [ $? = 3 ] && ok "run with no token exits 3" || bad "no token: $r"
sc "$d/p1" release >/dev/null
GIT_COMMITTER_DATE="2020-01-01T00:00:00Z" sc "$d/p1" claim | grep -q '^claimed' || bad "claim with old GIT_COMMITTER_DATE"
c=$(sed -n 2p "$d/p1/.git/c3-sne-claim"); [ "$(( $(date +%s) - $(git -C "$d/p1" log -1 --format=%ct "$c") ))" -lt 300 ] && ok "claim time ignores GIT_COMMITTER_DATE" || bad "backdated claim"
# round-4 regressions
git init -q --bare "$d/o3.git"; git -C "$d/seed" push -q "$d/o3.git" HEAD:refs/heads/main
git -C "$d/o3.git" config receive.denyNonFastForwards true
git clone -q "$d/o3.git" "$d/q1"; git clone -q "$d/o3.git" "$d/q2"
export C3_SNE_POOL='[{"url":"https://h/envA"}]'
sc "$d/q1" claim | grep -q '^claimed' || bad "q1 claim"
tip0=$(git -C "$d/o3.git" rev-parse refs/heads/c3-sne-claim/envA)
bash -c "cd '$d/q1' && bash '$d/c3-sne.sh' renew" >/dev/null 2>&1
tip1=$(git -C "$d/o3.git" rev-parse refs/heads/c3-sne-claim/envA)
[ "$tip0" != "$tip1" ] && ok "renew works when force pushes are denied (fast-forward)" || bad "renew under denyNonFastForwards did not move the ref"
# backdate tip by writing an old parent chain: make the remote tip old via a fast-forward commit
old=$(GIT_AUTHOR_DATE="2020-01-01T00:00:00Z" GIT_COMMITTER_DATE="2020-01-01T00:00:00Z" git -C "$d/q1" -c user.name=t -c user.email=t@t commit-tree -p "$tip1" -m old 4b825dc642cb6eb9a060e54bf8d69288fbee4904)
git -C "$d/q1" push -q origin "$old:refs/heads/c3-sne-claim/envA"
r=$(sc "$d/q2" claim 2>&1); case "$r" in *"took over"*) ok "stale takeover works when force pushes are denied";; *) bad "takeover under denyNonFastForwards: $r";; esac
# release failure keeps state
sc "$d/q2" status >/dev/null
r=$(C3_SNE_LOCK_REPO=/nonexistent/repo.git sc "$d/q2" release 2>&1); rc=$?
[ "$rc" = 3 ] && [ -f "$d/q2/.git/c3-sne-claim" ] && ok "release against unreachable repo exits 3, state kept" || bad "release unreachable rc=$rc: $r"
sc "$d/q2" release | grep -q released && ok "release after the failure works" || bad "release retry"
# slow server: parallel stale runs must not lose the claim
git init -q --bare "$d/o4.git"; git -C "$d/seed" push -q "$d/o4.git" HEAD:refs/heads/main
printf '#!/bin/sh\nsleep 1\n' > "$d/o4.git/hooks/post-receive"; chmod +x "$d/o4.git/hooks/post-receive"
git clone -q "$d/o4.git" "$d/s1"
sc "$d/s1" claim | grep -q '^claimed' || bad "s1 claim"
touch -t 202001010000 "$d/s1/.git/c3-sne-claim"
sr=$(for i in 1 2 3; do sc "$d/s1" run bash -c 'echo go' 2>&1 & sleep 0.3; done; wait)
[ "$(echo "$sr" | grep -c '^go$')" = 3 ] && [ -f "$d/s1/.git/c3-sne-claim" ] && ok "slow remote: 3 staggered stale runs all succeed" || bad "slow remote runs: $sr"
# round-5 regressions
git init -q --bare "$d/o5.git"; git -C "$d/seed" push -q "$d/o5.git" HEAD:refs/heads/main
git clone -q "$d/o5.git" "$d/t1"
export C3_SNE_POOL='[{"url":"https://h/envA"},{"url":"https://h/envB"}]'
sc "$d/t1" claim | grep -q '^claimed' || bad "t1 claim"
e=$(sc "$d/t1" status | cut -d' ' -f1)
printf '#!/bin/sh\nsleep 3\n' > "$d/o5.git/hooks/post-receive"; chmod +x "$d/o5.git/hooks/post-receive"
touch -t 202001010000 "$d/t1/.git/c3-sne-claim"
(cd "$d/t1" && bash "$d/c3-sne.sh" run true >/dev/null 2>&1 & p=$!; sleep 1.5; kill -TERM $p 2>/dev/null; wait $p 2>/dev/null)
sleep 3.5
touch -t 202001010000 "$d/t1/.git/c3-sne-claim"
r=$(sc "$d/t1" run bash -c 'echo ran' 2>&1)
echo "$r" | grep -q '^ran$' && ok "run after a killed renew still holds the claim" || bad "killed renew then run: $r"
# release vs in-flight renew, claim vs in-flight renew
touch -t 202001010000 "$d/t1/.git/c3-sne-claim"
(sc "$d/t1" run true >/dev/null 2>&1 &); sleep 0.7
r=$(sc "$d/t1" release 2>&1)
sleep 1; t=$(git -C "$d/o5.git" for-each-ref 'refs/heads/c3-sne-claim/*' | wc -l | tr -d ' ')
[ "$t" = 0 ] && [ ! -f "$d/t1/.git/c3-sne-claim" ] && ok "release during an in-flight renew really releases" || bad "release vs renew: $r refs=$t"
sc "$d/t1" claim | grep -q '^claimed' || bad "t1 reclaim"
touch -t 202001010000 "$d/t1/.git/c3-sne-claim"
(sc "$d/t1" run true >/dev/null 2>&1 &); sleep 0.7
r=$(sc "$d/t1" claim 2>&1); sleep 3.5
t=$(git -C "$d/o5.git" for-each-ref 'refs/heads/c3-sne-claim/*' | wc -l | tr -d ' ')
[ "$t" = 1 ] && echo "$r" | grep -q 'already holding' && ok "claim during an in-flight renew doesn't take a second env" || bad "claim vs renew: $r refs=$t"
rm -f "$d/o5.git/hooks/post-receive"
[ "$fail" = 0 ] && echo ALL PASS || { echo SOME FAILED; exit 1; }
