import tempfile
import tomllib
import unittest
from pathlib import Path

from install_codex import install


class CodexInstallTests(unittest.TestCase):
    def test_preserves_settings_and_refuses_conflicts(self):
        with tempfile.TemporaryDirectory() as directory:
            config = Path(directory) / "config.toml"
            original = 'model = "example"\n[mcp_servers.other]\ncommand = "other"\n'
            config.write_text(original)
            backup = install(config, "/venv/python", "/project/gateway.py")
            self.assertEqual(backup.read_text(), original)
            parsed = tomllib.loads(config.read_text())
            self.assertEqual(parsed["mcp_servers"]["other"]["command"], "other")
            self.assertIsNone(install(config, "/venv/python", "/project/gateway.py"))
            with self.assertRaises(ValueError):
                install(config, "/different", "/project/gateway.py")
