#!/usr/bin/env python3
import http.server, subprocess, os

class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/back":
            env = os.environ.copy()
            env["YDOTOOL_SOCKET"] = "/run/ydotool.socket"
            # Envía XF86Back (158) y Alt+Left (56+105)
            subprocess.Popen(
                ["ydotool", "key", "158:1", "158:0", "56:1", "105:1", "105:0", "56:0"],
                env=env
            )
        self.send_response(200)
        self.end_headers()
    def log_message(self, *args):
        pass

http.server.HTTPServer(("127.0.0.1", 18923), Handler).serve_forever()
