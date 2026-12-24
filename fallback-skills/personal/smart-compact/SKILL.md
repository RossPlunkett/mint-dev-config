---
name: smart-compact
description: Compact your own session - write a short handoff with the files to read again, then the session types /compact for itself, reads the handoff and goes on. Use when the person says "smart compact", "compact yourself" or types /smart-compact, and by yourself, without asking, past about 150,000 tokens at a good moment. Only for the session a person or a planner talks with, never for a subagent, a builder or a reviewer, and not in a session that Agent Office runs.
---

# Smart compact

The person types nothing: a small script types `/compact` into your own terminal once your turn is over.

**Not for you** when you are a subagent, or when `printenv AGENT_OFFICE_WORKER_ID` prints something: the office looks after its own sessions.

## 1. The handoff

Write it to `~/.local/state/smart-compact/<what this session is>.md`, or bring the one you already keep up to date. Short, for yourself:

- the tasks, in the order of their importance, and the next step
- the person's decisions and rules that hold, in their words where the words matter
- questions still open with them
- what runs right now: helpers and their task, background commands, monitors, worktrees, branches
- traps; and what is done, in a line or two
- last: the skills to load again (`offsite` first, with your part's reference file, when you work off-site), and the files to read again, with full paths, only those you need

## 2. Compact

```sh
mkdir -p ~/.local/state/smart-compact
setsid ~/.agents/skills/smart-compact/scripts/compact-self <handoff file> >>~/.local/state/smart-compact/log 2>&1 </dev/null &
sleep 2; tail -n 2 ~/.local/state/smart-compact/log
```

Say in one sentence that you are compacting, aloud too when you speak, and **end your turn at once**: the script waits for that. Helpers and background commands go on meanwhile. It types only while the input line is empty, so it never mixes with what the person is typing, and it gives up after about 20 minutes.

It can type in kitty (with the remote control this repository sets up) and in tmux. Anywhere else it says "no terminal I can type into": then tell the person that the handoff is ready and that they type `/compact`.

## 3. Afterwards

You are told to read the handoff. Read it whole, load the skills it names again before you go on (a compaction keeps only a summary of them), then its files, tell the person in one sentence that you are back, and go on with the next step. Don't check on helpers, monitors or other machines: you were gone for a moment only, and what ends reports by itself.

## Your model: only for an orchestrator

The planning session and an off-site orchestrator have two models: one for working, one while the person talks with them. `office-codex roles` says which two, and after how many minutes without the person you go back (the Orchestrator lines; a line of your floor goes before the office's). No such lines: change nothing. The same script changes it, through the picker and for this session only. Never type `/model` or `/effort` with a value yourself: that saves it for every session.

- **The person starts talking:** run it without a handoff, with `--model person`, answer them and end your turn: it switches then. Helpers and background commands go on.
- **Set one timer** for that many minutes after their last words. When it fires, they have said nothing since and nothing of theirs is open: handoff (step 1), then compact with `--model working`.
- **A compaction while they are away that long**, or when nobody ever talked with you, takes `--model working` too.

```sh
setsid ~/.agents/skills/smart-compact/scripts/compact-self --model person|working [--floor <your floor>] [<handoff file>] >>~/.local/state/smart-compact/log 2>&1 </dev/null &
```

It leaves a model that is neither of the two, and types nothing where both are the same. When the picker looks different it presses Escape, goes on, and its log and the line after a compaction say that the model was not changed: tell the person.

## When to say so

Past about 150,000 tokens, compact at the next good moment without asking, also when a person talks with you: something is finished, or nothing is going on between you. Never in the middle of something with them, such as a question they haven't answered or a thing they are waiting to see. No reminders: say it in one sentence and do it. Not again before you have grown by about 40,000. An orchestrator nobody talks with does it at about 160,000, as its own instructions say. (Ross, 23 December 2026: "You can just go ahead and compact yourself, unless we're actively in the middle of something.")

The size is the last `usage` in this session's file in `~/.claude/projects/`: `input_tokens` + `cache_read_input_tokens` + `cache_creation_input_tokens`.
