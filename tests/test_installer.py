import json
import re
import shutil
import subprocess
import unittest

from helpers import INSTALLER, SAMPLES, TemporaryStateTest


class InstallerTest(TemporaryStateTest):
    def setUp(self):
        super().setUp()
        self.settings = self.root / "settings.json"
        shutil.copyfile(SAMPLES / "settings.json", self.settings)
        self.original = self.settings.read_text()

    def run_tool(self, name, *extra):
        arguments = ["--settings", self.settings, "--state-dir", self.state_dir, *extra]
        return self.run_script(INSTALLER / name, arguments=arguments)

    def apply(self, name):
        code, output, _ = self.run_tool(name)
        self.assertEqual(code, 0)
        diff_id = re.search(r"Diff id: (\w+)", output).group(1)
        code, output, error = self.run_tool(name, "--apply", diff_id)
        self.assertEqual(code, 0, error)
        return output

    def read(self):
        return json.loads(self.settings.read_text())

    def write(self, settings):
        self.settings.write_text(json.dumps(settings, indent=2) + "\n")

    def run_shell(self, command, data):
        return subprocess.run(
            ["sh", "-c", command],
            input=json.dumps(data).encode(),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            env=self.environment,
        )

    def test_dry_run_changes_nothing(self):
        files_before = sorted(self.root.rglob("*"))
        code, output, _ = self.run_tool("install.py")
        self.assertEqual(code, 0)
        self.assertIn("+  \"statusLine\"", output)
        self.assertEqual(self.settings.read_text(), self.original)
        self.assertEqual(sorted(self.root.rglob("*")), files_before)

    def test_install_keeps_existing_settings_and_makes_a_backup(self):
        before = self.read()
        self.apply("install.py")
        after = self.read()
        for event_name, groups in before["hooks"].items():
            self.assertEqual(after["hooks"][event_name][: len(groups)], groups)
            self.assertEqual(len(after["hooks"][event_name]), len(groups) + 1)
        for key in set(before) - {"hooks"}:
            self.assertEqual(after[key], before[key])
        self.assertIn("café", self.settings.read_text())
        backups = list(self.root.glob("settings.json.claude-meter-backup-*"))
        self.assertEqual([b.read_text() for b in backups], [self.original])

    def test_async_is_only_used_where_order_does_not_matter(self):
        self.apply("install.py")
        async_events = set()
        for event_name, groups in self.read()["hooks"].items():
            if groups[-1]["hooks"][0].get("async"):
                async_events.add(event_name)
        self.assertEqual(
            async_events, {"PostToolUse", "PostToolUseFailure", "PermissionRequest"}
        )

    def test_second_install_changes_nothing(self):
        self.apply("install.py")
        installed = self.settings.read_text()
        self.assertIn("No change needed", self.apply("install.py"))
        self.assertEqual(self.settings.read_text(), installed)
        self.assertEqual(len(list(self.root.glob("*backup*"))), 1)

    def test_install_then_uninstall_restores_the_original(self):
        self.apply("install.py")
        self.apply("uninstall.py")
        self.assertEqual(self.settings.read_text(), self.original)
        self.assertFalse((self.state_dir / "bin").exists())

    def test_uninstall_keeps_hooks_added_later(self):
        self.apply("install.py")
        settings = self.read()
        later = {"type": "command", "command": "echo later"}
        # One in its own group, one placed inside the Claude Meter group.
        settings["hooks"]["Stop"].append({"hooks": [later]})
        settings["hooks"]["PostToolUse"][0]["hooks"].append(later)
        self.write(settings)
        self.apply("uninstall.py")
        hooks = self.read()["hooks"]
        self.assertEqual(hooks["PostToolUse"], [{"hooks": [later]}])
        self.assertEqual(hooks["Stop"][-1], {"hooks": [later]})
        self.assertNotIn("hook.py", self.settings.read_text())

    def test_existing_status_line_keeps_working_and_is_restored(self):
        previous = {"type": "command", "command": "echo mine", "padding": 2}
        self.write({"statusLine": previous})
        self.apply("install.py")
        self.apply("install.py")
        self.assertEqual(self.read()["statusLine"]["padding"], 2)
        result = self.run_shell(self.read()["statusLine"]["command"], {})
        self.assertEqual(result.stdout.decode(), "mine\n5h -- | 7d --\n")
        self.apply("uninstall.py")
        self.assertEqual(self.read(), {"statusLine": previous})

    def test_uninstall_leaves_a_status_line_chosen_later(self):
        self.apply("install.py")
        mine = {"type": "command", "command": "echo mine"}
        self.write({**self.read(), "statusLine": mine})
        self.apply("uninstall.py")
        self.assertEqual(self.read()["statusLine"], mine)

    def test_uninstall_stops_if_earlier_status_line_is_unknown(self):
        self.apply("install.py")
        installed = self.settings.read_text()
        (self.state_dir / "install.json").unlink()
        code, _, error = self.run_tool("uninstall.py")
        self.assertEqual(code, 1)
        self.assertIn("statusLine", error)
        self.assertEqual(self.settings.read_text(), installed)

    def test_installed_commands_run_in_a_shell(self):
        # The temporary path has spaces and an apostrophe, so quoting matters.
        self.apply("install.py")
        status_line = self.run_shell(self.read()["statusLine"]["command"], {})
        self.assertEqual(status_line.stdout, b"5h -- | 7d --\n")
        command = self.read()["hooks"]["UserPromptSubmit"][-1]["hooks"][0]["command"]
        event = {"session_id": "x", "hook_event_name": "UserPromptSubmit", "cwd": "/a/b"}
        self.assertEqual(self.run_shell(command, event).returncode, 0)
        self.assertTrue((self.state_dir / "sessions" / "x.json").exists())

    def test_missing_scripts_do_not_block_claude_code(self):
        self.apply("install.py")
        shutil.rmtree(self.state_dir / "bin")
        command = self.read()["hooks"]["UserPromptSubmit"][-1]["hooks"][0]["command"]
        result = self.run_shell(command, {})
        self.assertEqual((result.returncode, result.stdout), (0, b""))

    def test_apply_refuses_a_diff_that_was_not_approved(self):
        _, output, _ = self.run_tool("install.py")
        diff_id = re.search(r"Diff id: (\w+)", output).group(1)
        self.write({**self.read(), "model": "sonnet"})
        changed = self.settings.read_text()
        code, _, error = self.run_tool("install.py", "--apply", diff_id)
        self.assertEqual(code, 1)
        self.assertIn("not the approved one", error)
        self.assertEqual(self.settings.read_text(), changed)
        self.assertFalse(self.state_dir.exists())

    def test_ask_only_accepts_a_clear_yes(self):
        self.apply("install.py")
        installed = self.settings.read_text()
        arguments = ["--settings", self.settings, "--state-dir", self.state_dir, "--ask"]
        uninstaller = INSTALLER / "uninstall.py"
        for answer in ("", "\n", "no\n", "y\n"):
            with self.subTest(answer=answer):
                code, output, _ = self.run_script(uninstaller, answer, arguments)
                self.assertEqual(code, 0)
                self.assertIn('-  "statusLine"', output)
                self.assertEqual(self.settings.read_text(), installed)
        self.run_script(uninstaller, "yes\n", arguments)
        self.assertEqual(self.settings.read_text(), self.original)

    def test_ask_does_not_ask_when_nothing_changes(self):
        self.apply("install.py")
        installed = self.settings.read_text()
        (self.state_dir / "bin" / "hook.py").write_text("old version")
        code, output, _ = self.run_tool("install.py", "--ask")
        self.assertEqual(code, 0)
        self.assertNotIn("Type yes", output)
        self.assertEqual(self.settings.read_text(), installed)
        # Running it again still updates the scripts.
        new_script = (self.state_dir / "bin" / "hook.py").read_text()
        self.assertNotEqual(new_script, "old version")

    def test_invalid_settings_are_refused(self):
        for text in ("{broken", "[]", '{"hooks": []}', '{"hooks": {"Stop": {}}}'):
            with self.subTest(text=text):
                self.settings.write_text(text)
                code, _, _ = self.run_tool("install.py")
                self.assertEqual(code, 1)
                self.assertEqual(self.settings.read_text(), text)

    def test_missing_settings_file_is_created(self):
        self.settings.unlink()
        self.apply("install.py")
        self.assertIn("statusLine", self.read())


if __name__ == "__main__":
    unittest.main()
