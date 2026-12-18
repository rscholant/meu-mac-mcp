import importlib.util
import io
import runpy
import sys
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import Mock, patch

spec = importlib.util.spec_from_file_location(
    "computer_main", Path(__file__).resolve().parents[1] / "modules/mac-cua/main.py"
)
computer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(computer)


class PromptTests(unittest.TestCase):
    def test_screen_prompt_only_runs_on_explicit_request(self):
        prompt = Mock()
        modules = {
            "app._lib.accessibility": SimpleNamespace(check_accessibility_permission=lambda: True),
            "app._lib.screenshot": SimpleNamespace(
                check_screen_recording_permission=lambda: False,
                prompt_screen_recording_permission=prompt,
            ),
        }
        with patch.dict(sys.modules, modules), redirect_stdout(io.StringIO()):
            for argument in ("--permission-status", "--request-screen-permission"):
                with patch.object(sys, "argv", ["main.py", argument]):
                    runpy.run_path(spec.origin, run_name="__main__")
                self.assertEqual(prompt.call_count, int(argument == "--request-screen-permission"))

    def test_prompt_is_claimed_once_per_permission(self):
        values = {}
        defaults = SimpleNamespace(
            boolForKey_=lambda key: values.get(key, False),
            setBool_forKey_=lambda value, key: values.update({key: value}),
        )
        factory = SimpleNamespace(alloc=lambda: SimpleNamespace(initWithSuiteName_=lambda _: defaults))
        with patch.dict(sys.modules, {"Foundation": SimpleNamespace(NSUserDefaults=factory)}):
            self.assertTrue(computer.claim_prompt("screenRecording"))
            self.assertFalse(computer.claim_prompt("screenRecording"))
            self.assertTrue(computer.claim_prompt("accessibility.com.apple.finder"))
