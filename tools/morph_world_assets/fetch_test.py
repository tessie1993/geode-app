"""Regression test for fetch.py's host allowlist (no network): python3 tools/morph_world_assets/fetch_test.py"""
import http.server
import pathlib
import sys
import threading
import unittest
import urllib.request

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import fetch  # noqa: E402


class Redirects(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(302)
        self.send_header("Location", "http://169.254.169.254/latest/meta-data/")
        self.end_headers()

    def log_message(self, *args):
        pass


class FetchAllowlist(unittest.TestCase):
    def test_the_two_real_hosts_pass(self):
        for url in ("https://www.blenderkit.com/api/v1/search/?query=x",
                    "https://assets.blendkit.com/assets/a/files/b.blend?Signature=c"):
            self.assertEqual(fetch.checked(url), url)

    def test_other_urls_are_refused_before_any_request(self):
        opened = []
        fetch.OPENER = type("Opener", (), {"open": lambda self, *a, **k: opened.append(a)})()
        for url in ("http://www.blenderkit.com/api/v1/search/",
                    "https://169.254.169.254/latest/meta-data/",
                    "https://localhost/x",
                    "https://www.blenderkit.com.attacker.example/x",
                    "https://attacker.example/www.blenderkit.com/",
                    "https://www.blenderkit.com@attacker.example/x",
                    "https://user:pw@www.blenderkit.com/x",
                    "https://www.blenderkit.com:8443/x",
                    "file:///etc/passwd",
                    "ftp://assets.blendkit.com/x"):
            with self.assertRaises(SystemExit, msg=url):
                fetch.get(url)
        self.assertEqual(opened, [])

    def test_a_redirect_is_not_followed(self):
        server = http.server.HTTPServer(("127.0.0.1", 0), Redirects)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            opener = urllib.request.build_opener(fetch.NoRedirect)
            with self.assertRaises(SystemExit) as refused:
                opener.open(f"http://127.0.0.1:{server.server_port}/", timeout=10)
            self.assertIn("169.254.169.254", str(refused.exception))
        finally:
            server.shutdown()
            server.server_close()

    def test_the_api_key_stays_on_the_api_host(self):
        sent = []

        class Reply:
            def __enter__(self):
                return self

            def __exit__(self, *exc):
                return False

            def read(self):
                return b"{}"

        fetch.OPENER = type("Opener", (), {"open": lambda self, req, **k: sent.append(req) or Reply()})()
        fetch.os.environ["BLENDERKIT_API_KEY"] = "k"
        try:
            fetch.get("https://www.blenderkit.com/api/v1/search/")
            fetch.get("https://assets.blendkit.com/a.blend")
        finally:
            del fetch.os.environ["BLENDERKIT_API_KEY"]
        self.assertEqual([r.get_header("Authorization") for r in sent], ["Bearer k", None])


if __name__ == "__main__":
    unittest.main()
