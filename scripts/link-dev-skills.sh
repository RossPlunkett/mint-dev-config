#!/usr/bin/env bash
# The development skill of each of our repositories, for every agent on this machine:
# ~/.agents/skills/<skill> and ~/.claude/skills/<skill> lead to it in a checkout, so that it is as
# new as the checkout. An office's own checkout comes first, then ~/dev. A folder that is a copy is
# left alone and named; --replace puts a link in its place (the copy is kept in ~/.local/state/mint-dev-config/skills).
# Run it again once an office has cloned its projects; it changes only what is different.
# --check changes nothing, names the skills that have a checkout here and no link, and exits 1 then.
set -euo pipefail
replace="${1:-}" unlinked=0
pairs=(csoundfreak:rofdev drift:driftdev drift-native:nativedriftdev life-sauce:lifesaucedev
    lore:loredev new-agent-office:officedev)
[[ "$replace" == --check ]] || mkdir -p "$HOME/.agents/skills" "$HOME/.claude/skills"
for pair in "${pairs[@]}"; do
    repo="${pair%%:*}" skill="${pair#*:}" from=
    for place in "$HOME"/office-*/floors/RossPlunkett/"$repo" "$HOME/dev/ross-o-fone/$repo" "$HOME/dev/$repo"; do
        [[ -f "$place/cli-skills/$skill/SKILL.md" ]] && { from="$place/cli-skills/$skill"; break; }
    done
    [[ -n "$from" ]] || { printf '%s: no checkout of %s here yet\n' "$skill" "$repo"; continue; }
    if [[ "$replace" == --check ]]; then
        [[ -f "$HOME/.agents/skills/$skill/SKILL.md" && -f "$HOME/.claude/skills/$skill/SKILL.md" ]] || { printf '%s is not linked\n' "$skill"; unlinked=1; }
        continue
    fi
    for link in "$HOME/.agents/skills/$skill" "$HOME/.claude/skills/$skill"; do
        if [[ -L "$link" ]]; then
            [[ -f "$link/SKILL.md" ]] && continue   # it leads to a checkout already
            rm -- "$link"
        elif [[ -e "$link" ]]; then
            [[ "$replace" == --replace ]] || { printf '%s is a copy, left as it is (--replace links it)\n' "$link"; continue; }
            mkdir -p "$HOME/.local/state/mint-dev-config/skills"
            mv -- "$link" "$HOME/.local/state/mint-dev-config/skills/$(basename "$(dirname "$(dirname "$link")")")-$skill.$(date +%s).old-copy"
        fi
        ln -s "$from" "$link"
        printf '%s -> %s\n' "$link" "$from"
    done
done
exit "$unlinked"
