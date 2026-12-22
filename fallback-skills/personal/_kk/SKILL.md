---
name: _kk
description: The user is sure. Do the request, commit and push it, and ask nothing unless it is critical. Only when the user types /_kk.
disable-model-invocation: true
---

`/_kk` means: "I'm sure I want this done. Just do it, push it, and don't ask me again unless it's critical."

The request is the text after `/_kk`. With no text, it is what you just proposed or were asked to do.

1. Do all of it. Don't ask for confirmation, offer options or stop at a plan. Where there is a choice, take the sensible one and say which in your report.
2. Check it works with the project's own tests or checks.
3. Commit and push to the branch the work belongs on (the repo's `dev` branch where that is its convention).
4. Report briefly what was done and pushed.

Ask only if it is critical: going ahead would destroy or lose something that can't be recovered (force-push, deleting data or branches), expose a secret, spend money, or affect other people or production beyond what was asked. A failing check is not a reason to push anyway: fix it, or say what failed.

This covers the one request it was typed with, not later ones.
