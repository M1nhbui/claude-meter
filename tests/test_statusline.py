import json
import unittest

from helpers import SAMPLES, SCRIPTS, TemporaryStateTest

RESET = 4000000000


def make_input(five_hour=None, seven_day=None):
    limits = {}
    for name, values in (("five_hour", five_hour), ("seven_day", seven_day)):
        if values:
            limits[name] = {"used_percentage": values[0], "resets_at": values[1]}
    return {"session_id": "a", "rate_limits": limits}


class StatusLineTest(TemporaryStateTest):
    def run_status_line(self, data):
        code, output, _ = self.run_script(SCRIPTS / "statusline.py", data)
        self.assertEqual(code, 0)
        return output

    def saved(self):
        return json.loads((self.state_dir / "limits.json").read_text())

    def test_sample_is_saved_and_printed(self):
        output = self.run_status_line((SAMPLES / "statusline.json").read_text())
        self.assertEqual(output, "5h 71% | 7d 41%\n")
        self.assertEqual(self.saved()["five_hour"]["used_percentage"], 71.4)
        self.assertEqual(self.saved()["seven_day"]["resets_at"], 4000500000)
        self.assertIn("updated_at", self.saved()["five_hour"])

    def test_missing_limits_keep_saved_values(self):
        self.run_status_line(make_input((50, RESET), (20, RESET)))
        before = self.saved()
        output = self.run_status_line({"session_id": "b"})
        self.assertEqual(output, "5h 50% | 7d 20%\n")
        self.assertEqual(self.saved(), before)

    def test_one_missing_window_keeps_its_saved_value(self):
        self.run_status_line(make_input((50, RESET), (20, RESET)))
        self.run_status_line(make_input(seven_day=(30, RESET)))
        self.assertEqual(self.saved()["five_hour"]["used_percentage"], 50)
        self.assertEqual(self.saved()["seven_day"]["used_percentage"], 30)

    def test_same_window_keeps_higher_percentage(self):
        self.run_status_line(make_input((50, RESET)))
        self.run_status_line(make_input((40, RESET)))
        self.assertEqual(self.saved()["five_hour"]["used_percentage"], 50)

    def test_later_reset_replaces_even_with_lower_percentage(self):
        self.run_status_line(make_input((90, RESET)))
        self.run_status_line(make_input((2, RESET + 18000)))
        self.run_status_line(make_input((95, RESET)))
        self.assertEqual(self.saved()["five_hour"]["used_percentage"], 2)

    def test_expired_window_is_not_shown_as_current(self):
        self.assertEqual(self.run_status_line(make_input((80, 1000))), "5h -- | 7d --\n")

    def test_bad_input_still_prints_a_line(self):
        bad_inputs = ["", "not json", "[]", "null", '{"rate_limits": null}',
                      '{"rate_limits": {"five_hour": null}}']
        bad_inputs.append(make_input(("71", RESET)))
        bad_inputs.append(make_input((None, RESET)))
        for data in bad_inputs:
            with self.subTest(data=data):
                self.assertEqual(self.run_status_line(data), "5h -- | 7d --\n")

    def test_damaged_saved_file_is_replaced(self):
        self.state_dir.mkdir()
        (self.state_dir / "limits.json").write_text("{broken")
        self.run_status_line(make_input((50, RESET)))
        self.assertEqual(self.saved()["five_hour"]["used_percentage"], 50)

    def test_unusable_state_folder_still_prints_new_values(self):
        self.state_dir.write_text("a file, not a folder")
        self.assertEqual(self.run_status_line(make_input((50, RESET))), "5h 50% | 7d --\n")

    def test_concurrent_sessions_keep_the_highest_value(self):
        processes = [self.start_script(SCRIPTS / "statusline.py") for _ in range(20)]
        for percentage, process in enumerate(processes, start=1):
            process.stdin.write(json.dumps(make_input((percentage, RESET))).encode())
            process.stdin.close()
        for process in processes:
            process.wait()
            process.stdout.close()
            process.stderr.close()
        self.assertEqual(self.saved()["five_hour"]["used_percentage"], 20)

    def test_previous_command_gets_the_input_and_keeps_its_output(self):
        self.state_dir.mkdir()
        info = {"previous_status_line": {"type": "command", "command": "cat; exit 3"}}
        (self.state_dir / "install.json").write_text(json.dumps(info))
        data = json.dumps(make_input((50, RESET)))
        self.assertEqual(self.run_status_line(data), data + "\n5h 50% | 7d --\n")


if __name__ == "__main__":
    unittest.main()
