#!/usr/bin/env python3
"""Runs a command as a person at a terminal would: on a terminal of its own, below nothing an agent started.

  at-terminal.py OUT COMMAND...      answers come from ANSWERS, one `text of the question=answer` a line, each used once

What was on the screen goes to OUT, and the command's exit status to OUT.status when it is done.
"""
import os, pty, select, sys, time

out, command = sys.argv[1], sys.argv[2:]
answers = [line.split("=", 1) for line in os.environ.get("ANSWERS", "").splitlines()]
if os.fork():
    # The caller waits here, but the command is no child of it.
    while not os.path.exists(out + ".status"):
        time.sleep(0.02)
    sys.exit(int(open(out + ".status").read()))
os.setsid()
if os.fork():
    os._exit(0)
pid, terminal = pty.fork()
if not pid:
    os.execvp(command[0], command)
open(os.environ["WORK"] + "/pid", "w").write(str(pid))
screen, seen, end, status = b"", 0, time.time() + 50, None
while status is None:
    if select.select([terminal], [], [], 0.05)[0]:
        try:
            screen += os.read(terminal, 65536)
        except OSError:
            pass
    for i, (question, answer) in enumerate(answers):
        at = screen.find(question.encode(), seen)
        if at >= 0:
            seen = at + len(question)
            time.sleep(0.02)
            os.write(terminal, answer.encode() + b"\n")
            del answers[i]
            break
    done, code = os.waitpid(pid, os.WNOHANG)
    if done:
        status = os.waitstatus_to_exitcode(code)
    elif time.time() > end:
        os.kill(pid, 9)
        screen += b"\n(still waiting after 50 seconds)\n"
while select.select([terminal], [], [], 0)[0]:
    try:
        more = os.read(terminal, 65536)
    except OSError:
        break
    if not more:
        break
    screen += more
open(out, "wb").write(screen.replace(b"\r\n", b"\n"))
open(out + ".new", "w").write(str(status if status >= 0 else 128 - status))
os.rename(out + ".new", out + ".status")
