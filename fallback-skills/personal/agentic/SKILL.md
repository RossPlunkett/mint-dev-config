---
name: agentic
description: How work is split into slices and run by builder and reviewer subagents, "/agentic" - one orchestrator, builders one after another, then two master reviewers over the whole. Only for the agent that was given the work, never for a subagent.
---

# /agentic: how work gets done here

You were given the work, so you are its orchestrator: you plan it in slices, start the subagents, carry what one reports to the next, and finish it. **When the office runs you, or you work its cards off-site, follow its own text instead** (`office-tasks brief --offsite` prints it): it says the same, with the office's commands.

**When the person asks you to do it yourself, or directly, do it in this session, whatever its size:** no subagent, no card unless they want one, no arguing for slices. Your own typecheck and the tests that cover the change still hold.

## Slices

- A slice is what one builder can finish and commit by itself, described in a handoff file in the repository (`temporary-handoffs/<topic>/<nn>-<slice>.md`), with what the slices share in one file beside them.
- When the person starts to plan with you, wants an interview or says "grill me", and only then, read the development docs of the codebases being discussed yourself first: its skill, the core references, and every reference of the areas the work touches, whole.
- Every slice's handoff names its docs before its builder starts: the skill to load with its flags, the reference files to read, with the section, and those to edit so that they stay true. The builder knows only that and its work.
- Two to five slices that belong together make a card or a task: put related small work together, so that two reviews are worth it. One slice alone only when it is a really big thing, or must go out at once.

## The order

1. **Builders, one after another**, one slice each. When one has reported, see that its commits are on the branch, and start the next with what the last one says it has to know. **A slice gets no review of its own.**
2. **First master reviewer**, over the whole: every slice, after all are built. Finds and fixes, by reading and writing code only: no builds, no test runs.
3. **Second master reviewer**, over the whole again, the first one's fixes included. Finds and fixes, and is the only one who runs anything: the typecheck, small builds of what changed, the test files that cover it, and a C or C++ build when the work's handoff names it and this machine may do it.
4. **You finish:** merge, push where that is allowed, file the receipt if there is a card, remove the worktree and its branch.

Several cards or tasks can go on side by side, each in its own worktree with this order inside it.

## Models

The person's choice, else the card's, else `office-tasks models`. Without any of these ask once, before the first builder. They may change it in the middle; then it holds from the next subagent on. When a model fails at its provider, say so; don't change to another on your own.

## Testing

- Every test file, command and build has a time limit. One that hangs is a failure to write down, not something to wait for.
- Never run an unchanged test again hoping it passes.
- Many tests, a heavy build, or something to look at or measure is work of its own, on the machine meant for it.
- A failure that is there without the work too is reported, not fixed on the way.

## What each subagent is told

It knows only its task:

- "You are the builder of slice N (or the first, the second master reviewer) of <the work>; I am the orchestrator", and what you do with its report;
- the folder and branch, and that the repository's AGENTS.md or CLAUDE.md applies;
- the handoffs, its own first, and where to look for more: other handoffs, code, docs. It is a strong model: say what must be true at the end, not each step;
- it decides what can be undone and writes it down; only what the person alone can decide comes back to you;
- it commits only its own paths, in small commits, and never pushes, merges, resets, stashes or switches branches;
- it may start small helpers for a search or a question, if its program lets it;
- it reports in short plain words: what works, what it decided, what the next one has to know, bugs and leftovers it saw, what is unverified.

## Worktrees

One for each card or task, made by you, used by all its subagents. Done means gone: when the work is merged, remove it and its branch, after a look that everything is committed and merged. Never remove work that isn't.

## Questions, bugs, silence

- Answer subagents from the handoffs and the code. What only the person can decide you put to them, one question at a time, with a recommendation; whatever doesn't depend on it goes on.
- File bugs and leftovers as cards when they are reported (`office-tasks add --kind bug` or `lingering`), after looking for one that is there already. Subagents never file.
- A subagent that has been quiet for long: look at it, nudge it once, then stop it and start another with what the first had done. One that failed at its provider is resumed, not started twice.
