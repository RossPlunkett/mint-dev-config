---
name: kick
description: Hand the current task to a new session through the repository - write it down in temporary-handoffs/, commit only that file and push it. Use only when the person says "kick", "kick it" or "kick this" (or types /kick; "punt", its old name, means the same), never on your own, and never for "kick off" something, which means start it. Not the `handoff` skill, which saves to the system's temporary folder.
---

# Kick

The person wants to close this session and go on in a new one. Do it at once, and ask nothing. Start no new work, and leave everything as it is: uncommitted and staged files, stashes, running programs.

## 1. Look

Run `git status`, `git log -5 --oneline` and `git stash list` in the repository being worked on. Check what you are about to claim: a test you didn't see pass is not proved.

## 2. Write

Write the text to a new file in the system's temporary folder, outside the repository. The reader is an agent on any machine who knows nothing of this session. The first line is a title; catch reads it aloud, so make it a short, plain name for the task.

```markdown
# <The task, in a few plain words>

<One sentence: where the task stands, and what comes next.>

## The task
<What the person asked for, in their own words, quoted.>

## Done and proved
<Each with its proof: the commit, the test and its result.>

## Decided
<Each decision, by whom, and the reason. Mark which are the person's: those are closed.>

## Tried, and failed
<What, and why it failed.>

## Unfinished
<Exactly where: the checkout, the branch, the file and line. Every uncommitted, staged, untracked and stashed change: what it is, and that another machine doesn't have it. Programs still running, and how to reach or stop them.>

## Next step
<The one thing to do first, then the rest in order. Any decision that waits for the person.>

## Skills to use
<First, marked "load before any other work": the development skill of every project the next steps touch, with the flags for the parts they need, such as `rofdev --mathieu-lattice`, `officedev --server` or `nativedriftdev --render`. Then the others. Names, and what for.>
```

- Never write "talk to me" or "interview me" as words for the next session to act on: only the person says that, themselves.
- Point at files, cards and commits; don't copy them. Leave out a section that would be empty.
- Always name the development skills: the next session doesn't know the projects. A repository's own is in its `cli-skills/`, or named in its `AGENTS.md` or `CLAUDE.md`. Name one for each project touched, not only for the repository the kick is saved in.
- The repository may be public. Never write a password, key, token, private address or personal detail, nor a file name that gives one away. Write the home folder as `~`. Say where a secret is kept, never what it is.

## 3. Save

From inside the repository, run the script next to this file:

```bash
bash <this skill's folder>/scripts/kick-git save <short-topic> <the file>
```

It names the kick, adds what git knows, commits that one file and pushes it, on the current branch or on one of its own. It never touches the checkout, the index or the local branch, so don't commit, stash, pull or push around it. The repository's own checks may run before the push: allow ten minutes.

When it refuses the text, fix the text and run it again. When it names several remotes, choose with `save --remote <name> …`.

## 4. End

End with one sentence: what you kicked, and that a new session can catch it. "I kicked the login fix, and a new session can catch it."

When the script says the kick is not pushed, that sentence says so instead: "I kicked the login fix, but only on this machine, because the repository has no remote."

Where you speak aloud, that sentence is what you say.
