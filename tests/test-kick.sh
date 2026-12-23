#!/usr/bin/env bash
# kick and catch, in throwaway repositories with throwaway remotes.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
fail() { printf 'not ok - %s\n' "$1" >&2; [[ -z "${output:-}" ]] || printf '%s\n' "$output" | sed 's/^/  | /' >&2; exit 1; }
pass() { printf 'ok - %s\n' "$1"; }

export HOME="$work/home" GIT_CONFIG_NOSYSTEM=1
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE XDG_CONFIG_HOME
mkdir -p "$HOME"
git config --global user.name Fixture
git config --global user.email fixture@example.invalid
git config --global init.defaultBranch main
git config --global advice.detachedHead false

# The skills install into the one skills folder the way the others do; the tests run that copy.
mkdir -p "$work/config/scripts" "$work/config/manifests" "$work/config/dotfiles/local-bin" "$work/config/fallback-skills"
cp "$ROOT/scripts/install-skills.sh" "$work/config/scripts/"
cp "$ROOT/dotfiles/local-bin/sync-skills" "$work/config/dotfiles/local-bin/"
cp -R "$ROOT/fallback-skills/personal" "$work/config/fallback-skills/"
awk -F '\t' '$2 == "bundled"' "$ROOT/manifests/skills.tsv" >"$work/config/manifests/skills.tsv"
# Under their old names they were ours, and go; a skill of the person's of that name stays.
mkdir -p "$HOME/.agents/skills/punt" "$HOME/.agents/skills/pick-up" "$HOME/.claude/skills"
touch "$HOME/.agents/skills/punt/"{SKILL.md,.mint-dev-config-managed} "$HOME/.agents/skills/pick-up/SKILL.md"
ln -s "$HOME/.agents/skills/punt" "$HOME/.claude/skills/punt"
bash "$work/config/scripts/install-skills.sh" >/dev/null 2>&1 || fail 'skills do not install'
[[ ! -e "$HOME/.agents/skills/punt" && ! -L "$HOME/.claude/skills/punt" ]] || fail 'the old punt stayed'
[[ -e "$HOME/.agents/skills/pick-up/SKILL.md" ]] || fail "the person's own skill went"
for skill in kick catch; do
    for folder in .agents .claude; do
        cmp "$ROOT/fallback-skills/personal/$skill/SKILL.md" "$HOME/$folder/skills/$skill/SKILL.md" || fail "$skill not in $folder"
    done
done
kick="$HOME/.claude/skills/catch/../kick/scripts/kick-git"
[[ -x "$kick" ]] || fail 'catch does not reach the script through the link for Claude'
pass 'kick and catch install into the shared skills folder and reach Claude'

draft="$work/the draft.md"
printf '# The login fix\n\nThe tests pass; the redirect is next. See %s/notes. Run it in %s.\n' "$HOME" "$HOME" >"$draft"

commit() { # repository, file, text
    printf '%s\n' "$3" >"$1/$2"
    git -C "$1" add -- "$2"
    git -C "$1" commit -q -m "$3"
}
setup() { # name: a remote with one commit on main and a clone of it, both with a space in the path
    remote="$work/$1 remote.git" repo="$work/$1 clone"
    git init -q --bare "$remote"
    git clone -q "$remote" "$repo" 2>/dev/null
    commit "$repo" base.txt base
    git -C "$repo" push -q origin main
    git -C "$repo" remote set-head origin main
}
# Everything of the person's that a kick must leave alone.
state() {
    git -C "$1" status --porcelain=v2 --branch | grep -v '^# branch.ab'
    git -C "$1" ls-files --stage
    git -C "$1" diff --cached
    git -C "$1" diff
    git -C "$1" stash list
    git -C "$1" for-each-ref refs/heads refs/tags --format='%(refname) %(objectname)'
    git -C "$1" config --local --list
    (cd "$1" && find . -name .git -prune -o -type f -print0 | sort -z | xargs -0r sha256sum)
    [[ ! -d "$1/.git" ]] || { sha256sum "$1/.git/index" "$1/.git/HEAD" "$1/.git/FETCH_HEAD" "$1/.git/shallow" 2>/dev/null || true; }
}
save() { output="$(cd "$1" && "$kick" save "${2:-login}" "$draft" 2>&1)" || fail 'save failed'; }
take() { local dir="$1"; shift; output="$(cd "$dir" && "$kick" take "$@" 2>&1)" || fail 'take failed'; }
says() { [[ "$output" == *"$1"* ]] || fail "expected: $1"; }
waiting() { git -C "$1" ls-tree --name-only "$2" -- temporary-handoffs/ | grep '/kick-' || true; }
changes() { git -C "$1" diff-tree -r --root --no-commit-id --name-status "$2"; }
only_kick() { [[ "$(changes "$1" "$2")" =~ ^A.temporary-handoffs/kick-[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{6}-[a-z0-9-]+\.md$ ]] || fail "commit on $2 holds more than the kick"; }
own_branch() { git -C "$1" for-each-ref --format='%(refname:short)' 'refs/heads/kick-*' "${2:-refs/heads/kick-*}" | sort -u; }

# A work branch with waiting commits, no upstream, and a dirty checkout.
setup work
git -C "$repo" switch -q -c feature/login
commit "$repo" one.txt one
commit "$repo" two.txt two
printf 'stashed\n' >"$repo/base.txt"; git -C "$repo" stash -q
printf 'staged\n' >"$repo/one.txt"; printf 'new\n' >"$repo/a new file.txt"
git -C "$repo" add -- one.txt 'a new file.txt'
printf 'and changed again\n' >"$repo/one.txt"
printf 'untracked\n' >"$repo/loose file.txt"
before="$(state "$repo")"
mkdir "$repo/sub dir"
save "$repo/sub dir" 'Login: the FIX!'
rmdir "$repo/sub dir"
[[ "$(state "$repo")" == "$before" ]] || fail 'the kick disturbed the checkout'
[[ "$(git -C "$remote" rev-parse 'feature/login^')" == "$(git -C "$repo" rev-parse HEAD)" ]] || fail 'waiting commits not pushed'
only_kick "$remote" feature/login
[[ "$(git -C "$remote" for-each-ref | wc -l)" == 2 ]] || fail 'more than the work branch pushed'
text="$(git -C "$remote" show "feature/login:$(waiting "$remote" feature/login)")"
[[ "$text" == '# The login fix'* && "$text" == *'branch `feature/login`'* && "$text" == *'Uncommitted paths: 3'* ]] || fail "kick text: $text"
[[ "$text" == *'See ~/notes. Run it in ~.'* && "$text" != *"$work"* ]] || fail 'home folder named in the kick'
pass 'a work branch goes up with its waiting commits, and a dirty checkout stays as it was'

# On a second clone: catch, once.
git clone -q "$remote" "$work/second clone"
take "$work/second clone"
says 'Caught: kick-'; says 'login-the-fix.md'; says '# The login fix'; says 'branch feature/login'
[[ "$output" != *'Still waiting'* ]] || fail 'others said to wait'
[[ -z "$(waiting "$remote" feature/login)" ]] || fail 'caught kick still waits'
[[ "$(changes "$remote" feature/login | cut -f1 | tr -d '\n')" == AD || "$(changes "$remote" feature/login | cut -f1 | tr -d '\n')" == DA ]] || fail 'the mark is more than a move'
git -C "$work/second clone" fetch -q
git -C "$work/second clone" switch -q feature/login
[[ -f "$work/second clone/two.txt" ]] || fail 'the work is not on the named branch'
# The first machine can follow without losing its uncommitted work.
git -C "$repo" fetch -q
git -C "$repo" merge -q --ff-only origin/feature/login || fail 'the first clone cannot follow'
[[ "$(cat "$repo/one.txt")" == 'and changed again' ]] || fail 'uncommitted work lost'
for clone in "$repo" "$work/second clone"; do take "$clone"; says 'Nothing is waiting.'; done
pass 'a second clone catches it, and then nothing is waiting'

# A shared branch: only the kick goes there, on top of the newest; unpushed commits get their own branch.
setup shared
git clone -q "$remote" "$work/colleague"
commit "$repo" local.txt local
commit "$work/colleague" theirs.txt theirs
git -C "$work/colleague" push -q origin main
theirs="$(git -C "$remote" rev-parse main)"
git -C "$repo" config push.followTags true
git -C "$repo" tag -a -m private v0
before="$(state "$repo")"
save "$repo"
[[ "$(state "$repo")" == "$before" ]] || fail 'the kick disturbed the checkout'
[[ "$(git -C "$remote" rev-parse 'main^')" == "$theirs" ]] || fail 'kick not on top of theirs'
only_kick "$remote" main
own="$(own_branch "$remote")"
[[ "$(git -C "$remote" rev-parse "$own")" == "$(git -C "$repo" rev-parse HEAD)" ]] || fail 'unpushed commits have no branch of their own'
[[ "$(git -C "$remote" show "main:$(waiting "$remote" main)")" == *"branch \`$own\`"* ]] || fail 'kick does not name that branch'
[[ -z "$(git -C "$remote" tag)" ]] || fail 'a tag was pushed'
git -C "$remote" log -1 --format=%B main | grep -Fqx '[skip ci]' || fail 'a kick on a shared branch starts a build'
pass 'a shared branch gets only the kick, and unpushed commits get a branch the kick names'

# Another branch still carrying the waiting copy must not bring a caught kick back.
git -C "$remote" branch copy main
take "$work/colleague"; says 'Marked done on: remote origin, branch main'
take "$repo"; says 'Nothing is waiting.'
pass 'a kick done on one branch is done on all'

# A mark that cannot be written must leave the remote alone, not delete the branch.
setup unwritable
git -C "$repo" switch -q -c feature/unwritable; commit "$repo" one.txt one
save "$repo"
git clone -q "$remote" "$work/readonly clone"
refs="$(git -C "$remote" for-each-ref)"
chmod -R a-w "$work/readonly clone/.git/objects"
! output="$(cd "$work/readonly clone" && "$kick" take 2>&1)" || { chmod -R u+w "$work/readonly clone/.git/objects"; fail 'take claimed success without a mark'; }
chmod -R u+w "$work/readonly clone/.git/objects"
[[ "$(git -C "$remote" for-each-ref)" == "$refs" ]] || fail 'a failed mark changed the remote'
pass 'a mark that cannot be written changes nothing on the remote'

# The remote's default branch is shared, whatever its name.
setup trunk
git -C "$remote" branch trunk main; git -C "$remote" symbolic-ref HEAD refs/heads/trunk
git -C "$repo" fetch -q; git -C "$repo" switch -q trunk
commit "$repo" local.txt local
save "$repo"
only_kick "$remote" trunk
! git -C "$remote" cat-file -e trunk:local.txt 2>/dev/null || fail 'unpushed commit reached the default branch'
pass 'the default branch counts as shared under any name'

# A team's branch under another common name is shared too.
setup develop
git -C "$repo" switch -q -c develop; git -C "$repo" push -q origin develop
commit "$repo" local.txt local
save "$repo"
only_kick "$remote" develop
! git -C "$remote" cat-file -e develop:local.txt 2>/dev/null || fail 'unpushed commit reached develop'
pass 'develop counts as shared'

# Somebody pushed to the same work branch first.
setup diverged
git -C "$repo" switch -q -c topic
git -C "$repo" push -q origin topic
git clone -q -b topic "$remote" "$work/first"
commit "$work/first" theirs.txt theirs; git -C "$work/first" push -q
theirs="$(git -C "$remote" rev-parse topic)"
commit "$repo" mine.txt mine
save "$repo"
[[ "$(git -C "$remote" rev-parse 'topic^')" == "$theirs" ]] || fail 'kick not on top of theirs'
only_kick "$remote" topic
[[ "$(git -C "$remote" rev-parse "$(own_branch "$remote")")" == "$(git -C "$repo" rev-parse HEAD)" ]] || fail 'waiting commits lost'
pass 'when someone pushed first, the kick goes on top and the commits beside it'

# Somebody pushes in the very moment between looking and pushing.
setup race
git clone -q "$remote" "$work/quick"
commit "$work/quick" quick.txt quick
printf '#!/bin/sh\n[ -e "%s" ] || { touch "%s"; git -C "%s" push -q origin main; }\n' "$work/raced" "$work/raced" "$work/quick" >"$repo/.git/hooks/pre-push"
chmod +x "$repo/.git/hooks/pre-push"
save "$repo"
[[ -e "$work/raced" && "$(git -C "$remote" rev-parse 'main^')" == "$(git -C "$work/quick" rev-parse HEAD)" ]] || fail 'race lost a commit'
only_kick "$remote" main
pass 'a push that lands in between is kept under the kick'

# Two kicks at once, then two sessions catching at once.
setup twice
git clone -q "$remote" "$work/twin"
(cd "$repo" && "$kick" save same "$draft" >"$work/out1" 2>&1) & first=$!
(cd "$work/twin" && "$kick" save same "$draft" >"$work/out2" 2>&1) & second=$!
wait "$first" && wait "$second" || fail 'a simultaneous kick failed'
found="$(for ref in $(git -C "$remote" for-each-ref --format='%(refname)'); do waiting "$remote" "$ref"; done | sort -u | wc -l)"
[[ "$found" == 2 ]] || fail "two kicks at once left $found"
(cd "$repo" && "$kick" take >"$work/out1" 2>&1) & first=$!
(cd "$work/twin" && "$kick" take >"$work/out2" 2>&1) & second=$!
wait "$first" && wait "$second" || fail 'a simultaneous catch failed'
[[ "$(cat "$work/out1" "$work/out2" | grep '^Caught' | sort -u | wc -l)" == 2 ]] || { output="$(cat "$work/out1" "$work/out2")"; fail 'two sessions took the same kick'; }
take "$repo"; says 'Nothing is waiting.'
pass 'two kicks at once both arrive, and two sessions never take the same one'

# The newest first, the others mentioned, one by name.
setup several
for topic in older middle newest; do save "$repo" "$topic"; sleep 1; done
take "$repo"; says 'newest.md'; says 'Still waiting: 2'
take "$repo" older; says 'Caught: kick-'; says 'older.md'; says 'Still waiting: 1'
take "$repo" nonsense; says 'No waiting kick is named like'
pass 'the newest is taken first and the others are named'

# No remote: kept on a local branch, caught from there.
setup alone
git -C "$repo" remote remove origin
printf 'staged\n' >"$repo/base.txt"; git -C "$repo" add base.txt
index="$(sha256sum "$repo/.git/index")" at="$(git -C "$repo" rev-parse main)"
save "$repo"; says 'NOT pushed'; says 'no remote'
[[ "$(sha256sum "$repo/.git/index")" == "$index" && "$(git -C "$repo" rev-parse main)" == "$at" ]] || fail 'index or branch disturbed'
only_kick "$repo" "$(own_branch "$repo")"
take "$repo"; says '# The login fix'
take "$repo"; says 'Nothing is waiting.'; says 'Only this machine was searched'
pass 'without a remote the kick is kept here, and can be caught here'

# Refused by a rule on the branch: a branch of its own. Refused everywhere: kept here.
setup rule
printf '#!/bin/sh\n[ "$1" != refs/heads/main ] || { echo "main is protected"; exit 1; }\n' >"$remote/hooks/update"
chmod +x "$remote/hooks/update"
save "$repo"; says 'branch kick-'; says 'Not on main'
only_kick "$remote" "$(own_branch "$remote")"
take "$repo"; says 'Caught'
git -C "$repo" switch -q -c blocked
printf '#!/bin/sh\necho "read only"; exit 1\n' >"$remote/hooks/update"
refs="$(git -C "$remote" for-each-ref)"
save "$repo" refused; says 'NOT pushed'
[[ "$(git -C "$remote" for-each-ref)" == "$refs" ]] || fail 'refused push changed the remote'
take "$repo"; says 'refused.md'
pass 'a refused push falls back to its own branch, then to this machine'

# The person's own pre-push check has the last word.
setup hook
printf '#!/bin/sh\necho no >&2; exit 1\n' >"$repo/.git/hooks/pre-push"; chmod +x "$repo/.git/hooks/pre-push"
save "$repo"; says 'NOT pushed'
[[ "$(git -C "$remote" for-each-ref | wc -l)" == 1 ]] || fail 'pre-push hook bypassed'
pass 'a pre-push hook that refuses is obeyed'

# A linked worktree with a detached head, and a remote with another name.
setup linked
git -C "$repo" remote rename origin 'upstream'
git -C "$repo" worktree add -q --detach "$work/linked tree" main
commit "$work/linked tree" detached.txt detached
before="$(state "$work/linked tree")" main_before="$(state "$repo")"
save "$work/linked tree"; says 'remote upstream'
[[ "$(state "$work/linked tree")" == "$before" && "$(state "$repo")" == "$main_before" ]] || fail 'a worktree was disturbed'
[[ "$(git -C "$remote" rev-parse "$(own_branch "$remote")^")" == "$(git -C "$work/linked tree" rev-parse HEAD)" ]] || fail 'detached commits not pushed'
pass 'a detached head in a linked worktree kicks to a branch of its own'

# Several remotes and nothing says which: never guess.
setup remotes
git -C "$repo" remote rename origin alpha
git -C "$repo" remote add beta "$remote"
git -C "$repo" config --unset branch.main.remote
! output="$(cd "$repo" && "$kick" save login "$draft" 2>&1)" || fail 'several remotes were guessed between'
says '--remote'; says 'Nothing was committed'
[[ -z "$(own_branch "$repo")" ]] || fail 'a kick was kept although the skill runs it again'
output="$(cd "$repo" && "$kick" save --remote beta login "$draft")"; says 'remote beta, branch main'
take "$repo" --remote beta; [[ "$output" != *'Still waiting'* ]] || fail 'the same kick waits twice'
pass 'several remotes are never guessed between'

# In the middle of a merge, and of a rebase, with conflicts.
setup middle
git -C "$repo" switch -q -c side; commit "$repo" base.txt side
git -C "$repo" switch -q main; commit "$repo" base.txt main; git -C "$repo" push -q
git -C "$repo" switch -q side
for operation in merge rebase; do
    ! git -C "$repo" "$operation" main >/dev/null 2>&1 || fail 'fixture has no conflict'
    before="$(state "$repo")"
    save "$repo" "$operation"
    [[ "$(state "$repo")" == "$before" ]] || fail "the $operation was disturbed"
    take "$repo"; says "A $operation was in progress"
    git -C "$repo" "$operation" --abort || fail "the $operation cannot go on"
done
pass 'an unfinished merge or rebase stays as it was, and the kick says so'

# No commit yet, with an empty remote.
git init -q --bare "$work/empty.git"
git clone -q "$work/empty.git" "$work/unborn" 2>/dev/null
printf 'x\n' >"$work/unborn/x"; git -C "$work/unborn" add x
save "$work/unborn"
[[ "$(git -C "$work/unborn" status --porcelain)" == 'A  x' ]] || fail 'unborn index disturbed'
[[ -z "$(git -C "$work/empty.git" for-each-ref refs/heads/main)" ]] || fail 'a kick created main'
only_kick "$work/empty.git" "$(own_branch "$work/empty.git")"
pass 'a repository without a first commit can kick'

# What must never be pushed, and what isn't a repository.
setup secret
printf '# Title\n\nkey: %s%s\n' 'gh' 'p_aaaaaaaaaaaaaaaaaaaaaaaa' >"$work/secret.md"
! output="$(cd "$repo" && "$kick" save x "$work/secret.md" 2>&1)" || fail 'a token was accepted'
says 'line 3'; [[ "$output" != *p_aaaa* ]] || fail 'the token was repeated'
[[ -z "$(waiting "$remote" main)" ]] || fail 'a token was pushed'
! output="$(cd "$work" && "$kick" take 2>&1)" || fail 'a folder outside git was accepted'
says 'not in a git repository'
pass 'a token in the text stops the kick'

# The title goes into the commit message, and must not name the home folder either.
setup title
printf '# Tidy %s/notes\n\nText.\n' "$HOME" >"$work/titled.md"
output="$(cd "$repo" && "$kick" save tidy "$work/titled.md" 2>&1)" || fail 'save failed'
message="$(git -C "$remote" log -1 --format=%B main)"
[[ "$message" == 'kick: Tidy ~/notes'* && "$message" != *"$work"* ]] || { output="$message"; fail 'home folder named in the commit message'; }
pass 'the commit message writes the home folder as ~'

# A word picks by the kick's name, not by the branch it is on.
setup named
git -C "$repo" switch -q -c feature/widget
save "$repo" widget; sleep 1; save "$repo" other
take "$repo" widget
grep -Eq '^Caught: kick-.*-widget\.md$' <<<"$output" || fail 'the word matched the branch'
pass 'a word picks by the name of the kick'

# One made under the old name still waits, and the newest comes first whatever its name.
setup before
mkdir -p "$repo/temporary-handoffs"
printf '# An older one\n' >"$repo/temporary-handoffs/punt-2020-01-01-000000-older.md"
printf '# A newer one\n' >"$repo/temporary-handoffs/punt-2090-01-01-000000-newer.md"
git -C "$repo" add temporary-handoffs && git -C "$repo" commit -q -m 'old names' && git -C "$repo" push -q origin HEAD
save "$repo" between
take "$repo"; says 'Caught: punt-2090'; take "$repo"; says 'between.md'; take "$repo"; says 'older.md'
pass 'what was made as a punt is still caught, in the order of time'
