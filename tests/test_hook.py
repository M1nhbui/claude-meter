import fcntl
import json
import unittest

from helpers import SCRIPTS, TemporaryStateTest

SECRET = "private text that must not be saved"


class HookTest(TemporaryStateTest):
    def make_event(self, name, session_id="abc-123", **fields):
        return {
            "session_id": session_id,
            "hook_event_name": name,
            "cwd": "/Users/someone/code/my-project",
            "prompt": SECRET,
            "tool_input": {"command": SECRET},
            "last_assistant_message": SECRET,
            **fields,
        }

    def send_raw(self, data):
        code, output, _ = self.run_script(SCRIPTS / "hook.py", data)
        self.assertEqual(code, 0)
        self.assertEqual(output, "")

    def send(self, *names):
        for name in names:
            self.send_raw(self.make_event(name))

    def session(self, session_id="abc-123"):
        path = self.state_dir / "sessions" / f"{session_id}.json"
        return json.loads(path.read_text()) if path.exists() else None

    def test_status_after_each_event(self):
        expected = {
            "PostToolUse": "working",
            "PostToolUseFailure": "working",
            "PermissionRequest": "needs_you",
            "Stop": "done",
            "StopFailure": "stopped",
            "Interrupt": "stopped",
        }
        for event_name, status in expected.items():
            with self.subTest(event=event_name):
                self.send("UserPromptSubmit")
                self.assertEqual(self.session()["status"], "working")
                self.send(event_name)
                self.assertEqual(self.session()["status"], status)

    def test_tool_result_clears_needs_you(self):
        for event_name in ("PostToolUse", "PostToolUseFailure"):
            with self.subTest(event=event_name):
                self.send("UserPromptSubmit", "PermissionRequest", event_name)
                self.assertEqual(self.session()["status"], "working")

    def test_late_tool_event_does_not_reopen_a_finished_turn(self):
        for finish in ("Stop", "StopFailure", "Interrupt"):
            with self.subTest(finish=finish):
                self.send("UserPromptSubmit", finish)
                before = self.session()
                self.send("PostToolUse", "PostToolUseFailure")
                self.assertEqual(self.session(), before)

    def test_session_end_removes_and_late_events_do_not_restore(self):
        self.send("UserPromptSubmit", "SessionEnd")
        self.assertIsNone(self.session())
        self.send("PostToolUse", "Stop", "SessionEnd")
        self.assertIsNone(self.session())

    def test_turn_start_is_kept_until_the_next_prompt(self):
        self.send("UserPromptSubmit")
        path = self.state_dir / "sessions" / "abc-123.json"
        path.write_text(json.dumps({**self.session(), "turn_started_at": 1000}))
        self.send("PostToolUse", "Stop")
        self.assertEqual(self.session()["turn_started_at"], 1000)
        self.send("UserPromptSubmit")
        self.assertGreater(self.session()["turn_started_at"], 1000)

    def test_saved_fields_and_no_private_text(self):
        self.send("UserPromptSubmit", "PermissionRequest", "PostToolUse", "Stop")
        session = self.session()
        self.assertEqual(session["project"], "my-project")
        self.assertEqual(
            set(session),
            {"session_id", "project", "status", "turn_started_at", "last_event_at"},
        )
        for path in self.state_dir.rglob("*"):
            if path.is_file():
                self.assertNotIn(SECRET, path.read_text())

    def test_bad_input_is_ignored(self):
        unsafe = self.make_event("UserPromptSubmit", session_id="../escape")
        unknown = self.make_event("SomethingNew")
        for data in ("", "not json", "[]", "{}", unsafe, unknown):
            with self.subTest(data=data):
                self.send_raw(data)
        self.assertEqual(list(self.root.rglob("*.json")), [])

    def test_unusable_state_folder_exits_cleanly(self):
        self.state_dir.write_text("a file, not a folder")
        self.send("UserPromptSubmit")

    def test_busy_lock_gives_up_instead_of_hanging(self):
        self.state_dir.mkdir()
        with open(self.state_dir / "sessions.lock", "w") as lock_file:
            fcntl.flock(lock_file, fcntl.LOCK_EX)
            self.send("UserPromptSubmit")
        self.assertIsNone(self.session())

    def test_concurrent_sessions_do_not_overwrite_each_other(self):
        processes = [self.start_script(SCRIPTS / "hook.py") for _ in range(20)]
        for number, process in enumerate(processes):
            event = self.make_event("UserPromptSubmit", session_id=f"s{number}")
            process.stdin.write(json.dumps(event).encode())
            process.stdin.close()
        for process in processes:
            process.wait()
            process.stdout.close()
            process.stderr.close()
        for number in range(20):
            self.assertEqual(self.session(f"s{number}")["status"], "working")


if __name__ == "__main__":
    unittest.main()
