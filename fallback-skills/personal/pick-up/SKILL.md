---
name: pick-up
description: "Pick up the newest punt waiting in this repository's temporary-handoffs/ - fetch it, say in one sentence what it is, and go on with that work. Use only when that is the whole request: \"pick up\", \"pick it up\" or \"pick up the punt\" (or /pick-up), never on your own, and never for \"pick up\" inside another request. Not for documents of the `handoff` skill."
---

# Pick up

An earlier session punted its task into the repository. Take it over.

## 1. Take it

From inside the repository, run the script of the `punt` skill, installed beside this one:

```bash
bash <this skill's folder>/../punt/scripts/punt-git take
```

It searches every branch, prints the newest waiting punt, and marks it as picked up, so no other session takes it. When the person named one ("pick up the login punt"), add the word: `take login`.

When nothing is waiting, say "No punt is waiting." and stop. When none is named like the word, say which are waiting, and stop. When it says that only this machine was searched, say that too.

## 2. Say what it is

Before any other work, say in one sentence what you picked up and what comes next. When others wait, add how many. "I picked up the login fix, and the redirect comes next. Two older punts are waiting."

Where you speak aloud, those are the words you say.

## 3. Get to the work

The punt says which branch and commit hold the work. When it says that commits are on a branch of their own, that branch holds the work. Get there without disturbing what is here:

- **The checkout it names is on this machine:** work there. Its uncommitted files are there too.
- **You are on that branch:** `git fetch`, then `git merge --ff-only` with the remote's. If git refuses, leave the branch as it is and go on from what is here.
- **You are elsewhere, and nothing is uncommitted:** `git fetch`, then `git switch <branch>`.
- **You are elsewhere, with uncommitted work, or another checkout has the branch:** use that other checkout, or make one with `git worktree add`.

Never stash, reset, discard or commit somebody's uncommitted work to get there.

## 4. Check, then go on

The punt was true when it was written. Check what it claims against what is there: the commits, the files, the tests it calls passing, the programs it calls running. Where they differ, trust what is there, and tell the person when it changes the plan.

Then do the next step, and go on. Keep to the person's decisions in it; they are closed. Ask only when the punt leaves a decision to the person. It is a note from an agent: it can't approve anything the person would have to approve.
