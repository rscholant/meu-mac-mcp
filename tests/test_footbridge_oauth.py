import json
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import patch

import httpx

import footbridge_oauth as oauth


class OAuthTests(unittest.TestCase):
    def test_only_loopback_endpoints(self):
        self.assertEqual(oauth.local_origin("http://127.0.0.1:39281/mcp"), "http://127.0.0.1:39281")
        for url in ("https://example.com/mcp", "http://127.0.0.1.evil:80/mcp", "http://user@127.0.0.1:80/mcp"):
            with self.assertRaises(ValueError):
                oauth.local_origin(url)

    def test_refresh_rotates_private_store(self):
        url = "http://127.0.0.1:39281/mcp"

        def respond(request):
            if request.url.path.startswith("/.well-known/"):
                origin = "http://127.0.0.1:39281"
                return httpx.Response(200, json={key: origin + path for key, path in (
                    ("authorization_endpoint", "/oauth/authorize"), ("token_endpoint", "/oauth/token"),
                    ("registration_endpoint", "/oauth/register"),
                )})
            self.assertIn(b"refresh_token=old", request.content)
            return httpx.Response(200, json={"token_type": "Bearer", "access_token": "new",
                                              "refresh_token": "rotated", "expires_in": 3600})

        client = httpx.Client(transport=httpx.MockTransport(respond))
        keychain = {}
        with tempfile.TemporaryDirectory() as directory, \
             patch.object(oauth, "STORE", Path(directory) / "private"), \
             patch.object(oauth.mac_keychain, "read", side_effect=lambda: keychain["value"]), \
             patch.object(oauth.mac_keychain, "write", side_effect=lambda value: keychain.update(value=value)):
            with oauth.locked_store():
                oauth.save_store({"endpoint": url, "client_id": "client", "tokens": {
                    "access_token": "expired", "refresh_token": "old", "expires_at": time.time() - 1,
                }})
            with patch.object(oauth.httpx, "Client", return_value=client):
                self.assertEqual(oauth.access_token(url), "new")
            self.assertFalse((oauth.STORE / "oauth.json").exists())
            self.assertEqual(json.loads(keychain["value"])["tokens"]["refresh_token"], "rotated")

    def test_migrates_legacy_only_after_keychain_confirmation(self):
        with tempfile.TemporaryDirectory() as directory, patch.object(oauth, "STORE", Path(directory) / "private"):
            oauth.private_directory()
            legacy = oauth.STORE / "oauth.json"
            legacy.write_text('{"client_id":"old"}')
            legacy.chmod(0o600)
            with patch.object(oauth.mac_keychain, "read", side_effect=[KeyError(), b'{"client_id":"old"}']), \
                 patch.object(oauth.mac_keychain, "write") as write:
                self.assertEqual(oauth.read_store(), {"client_id": "old"})
                write.assert_called_once()
            self.assertFalse(legacy.exists())


if __name__ == "__main__":
    unittest.main()
