#!/usr/bin/env python3
"""No browsers or real window managers are started by these checks."""
import json
from pathlib import Path
import runpy
import subprocess
import unittest
from unittest.mock import patch

LAUNCHER = runpy.run_path(str(Path(__file__).resolve().parents[1] / "dotfiles/local-bin/chrome-clean-link"))


class BrowserLauncherTests(unittest.TestCase):
    def launch(self, replies, occupied=()):
        def output(args, **kwargs):
            value = replies[tuple(args)]
            if isinstance(value, Exception):
                raise value
            return value

        def nodes(args, **kwargs):
            return subprocess.CompletedProcess(args, 0 if args[4] in occupied else 1,
                                               "window\n" if args[4] in occupied else "", "")

        with patch("subprocess.check_output", side_effect=output) as query, \
             patch("subprocess.run", side_effect=nodes), \
             patch("subprocess.check_call") as call, \
             patch("os.execv") as execute, \
             patch("sys.argv", ["chrome-clean-link", "https://example.test/a?b=c"]):
            LAUNCHER["main"]()
        launcher = str(Path.home() / ".local/bin/chrome-clean")
        execute.assert_called_once_with(launcher, [launcher, "--new-window", "https://example.test/a?b=c"])
        return query, call

    def test_bspwm_reuses_next_empty_desktop_without_i3(self):
        query, call = self.launch({
            ("wmctrl", "-m"): "Name: bspwm\n",
            ("bspc", "query", "-D", "-m", "focused", "--names"): "1\n2\n3\nrof-agent\n",
            ("bspc", "query", "-D", "-d", "focused", "--names"): "1\n",
        }, occupied=("2",))
        call.assert_called_once_with(["bspc", "desktop", "3", "-f"])
        self.assertFalse(any(c.args[0][0] == "i3-msg" for c in query.call_args_list))

    def test_bspwm_creates_desktop_when_all_others_are_occupied(self):
        _, call = self.launch({
            ("wmctrl", "-m"): "Name: bspwm\n",
            ("bspc", "query", "-D", "-m", "focused", "--names"): "1\n2\n",
            ("bspc", "query", "-D", "-d", "focused", "--names"): "1\n",
            ("bspc", "query", "-D", "--names"): "1\n2\n10\nrof-agent\n",
        }, occupied=("2",))
        self.assertEqual([c.args[0] for c in call.call_args_list],
                         [["bspc", "monitor", "-a", "11"], ["bspc", "desktop", "11", "-f"]])

    def test_i3_keeps_next_unused_workspace_behavior(self):
        _, call = self.launch({
            ("wmctrl", "-m"): "Name: i3\n",
            ("i3-msg", "-t", "get_workspaces"): json.dumps([
                {"num": 2, "focused": True}, {"num": 3, "focused": False}]),
            ("i3-msg", "workspace number 4"): '[{"success":true}]',
        })
        call.assert_not_called()

    def test_no_supported_wm_still_opens_browser(self):
        unavailable = subprocess.CalledProcessError(1, "probe")
        self.launch({
            ("wmctrl", "-m"): "Name: labwc\n",
            ("bspc", "query", "-M", "-m", "focused"): unavailable,
            ("i3-msg", "-t", "get_version"): unavailable,
        })


if __name__ == "__main__":
    unittest.main()
