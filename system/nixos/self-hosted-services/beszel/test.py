"""The stats dashboard end to end: what a visitor sees, and that they can only look.

usage: test.py <Caddyfile serving :8090>

With KEEP_RUNNING set, the dashboard stays up afterwards, to look at it on :8090.
"""

import http.server
import json
import os
import pathlib
import signal
import socketserver
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.request

DASHBOARD = "http://127.0.0.1:8090"
HUB = "http://127.0.0.1:8091"
VIEWER = "viewer@homelab.local"
RUNNING, STOPPED = "a" * 64, "b" * 64

root = pathlib.Path(tempfile.mkdtemp())
# Beszel ignores a drive that looks the same as the root disk, so the fake ones
# are on another filesystem.
drives = pathlib.Path(tempfile.mkdtemp(dir="/dev/shm"))
processes = {}


class Podman(http.server.BaseHTTPRequestHandler):
    """The parts of Podman's API the agent reads: one running, one stopped container."""

    requests = []

    def address_string(self):
        return "agent"

    def log_message(self, *_):
        pass

    def do_GET(self):
        Podman.requests.append(("GET", self.path))
        path = self.path.split("?")[0]
        if path.endswith("/version"):
            body = {"Version": "5.8.1", "Components": [{"Name": "Podman Engine"}]}
        elif path.endswith("/containers/json"):
            body = [
                self.container(RUNNING, "sonarr", "running", "Up 2 hours"),
                self.container(STOPPED, "radarr", "exited", "Exited (0) 5 minutes ago"),
            ]
        elif path.endswith("/stats"):
            used = time.monotonic_ns() // 20
            body = {
                "read": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                "cpu_stats": {
                    "cpu_usage": {"total_usage": used},
                    "system_cpu_usage": time.monotonic_ns(),
                },
                "memory_stats": {"usage": 200 << 20, "stats": {}},
                "networks": {"eth0": {"rx_bytes": 1, "tx_bytes": 1}},
            }
        else:
            self.send_error(404)
            return
        data = json.dumps(body).encode()
        self.send_response(200)
        self.send_header("Server", "Libpod/5.8.1 (linux)")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def other(self):
        Podman.requests.append((self.command, self.path))
        self.send_error(405)

    do_POST = do_PUT = do_DELETE = other

    @staticmethod
    def container(id, name, state, status):
        return {
            "Id": id,
            "Names": ["/" + name],
            "Image": name,
            "State": state,
            "Status": status,
        }


class UnixServer(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
    daemon_threads = True


def request(method, url, body=None, token=None):
    """Returns the status and the parsed (or raw) body."""
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = token
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data, headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=10) as response:
            status, raw = response.status, response.read()
    except urllib.error.HTTPError as error:
        status, raw = error.code, error.read()
    try:
        return status, json.loads(raw)
    except ValueError:
        return status, raw.decode(errors="replace")


def records(collection):
    status, body = request("GET", f"{DASHBOARD}/api/collections/{collection}/records")
    assert status == 200, (collection, status, body)
    return body["items"]


def wait_for(what, probe, seconds=40):
    deadline = time.monotonic() + seconds
    last = None
    while time.monotonic() < deadline:
        try:
            if result := probe():
                print(f"ok: {what}", flush=True)
                return result
        except (OSError, AssertionError, KeyError, IndexError) as error:
            last = repr(error)
        time.sleep(0.3)
    raise SystemExit(f"timed out: {what} (last error: {last})")


def check(what, condition, detail=""):
    if not condition:
        raise SystemExit(f"FAILED: {what} {detail}")
    print(f"ok: {what}", flush=True)


def start(name, *command, **options):
    processes[name] = subprocess.Popen(command, start_new_session=True, **options)


def start_hub():
    subprocess.run(
        ["beszel-hub-prepare", VIEWER, root / "config.yml", root / "key.pub"],
        cwd=root / "hub",
        check=True,
    )
    start(
        "hub",
        "beszel-hub",
        "serve",
        "--http=127.0.0.1:8091",
        cwd=root / "hub",
        env=os.environ
        | {
            "AUTO_LOGIN": VIEWER,
            "DISABLE_PASSWORD_AUTH": "true",
            "CONTAINER_DETAILS": "false",
            "DISABLE_SSH": "true",
        },
    )


def start_agent():
    start(
        "agent",
        "beszel-agent-run",
        drives / "storage",
        drives / "storage-hdd",
        env=os.environ
        | {
            "STATE_DIRECTORY": str(root / "agent"),
            "FAKE_MOUNTS": str(root / "mounts"),
            "BESZEL_DRIVE_CHECK_SECS": "1",
            "DOCKER_HOST": f"unix://{root}/podman.sock",
            "HUB_URL": HUB,
            "KEY_FILE": str(root / "key.pub"),
            "TOKEN": "test-token",
            "DISABLE_SSH": "true",
            "DOCKER_STOPPED_CONTAINERS": "true",
            "DOCKER_IMAGE_CHECK": "false",
            "SKIP_GPU": "true",
            "SKIP_SYSTEMD": "true",
        },
    )


def stop(name):
    process = processes.pop(name)
    try:
        os.killpg(process.pid, signal.SIGTERM)
    except ProcessLookupError:
        pass
    process.wait(timeout=20)


def snapshot():
    """Everything a visitor must not be able to change, as the hub stores it."""
    tables = "users _superusers systems fingerprints alerts user_settings quiet_hours universal_tokens"
    return {
        table: subprocess.run(
            [
                "sqlite3",
                "-readonly",
                root / "hub/beszel_data/data.db",
                f"SELECT * FROM {table}"
                if table != "systems"
                else "SELECT id, name, host, port, users FROM systems",
            ],
            check=True,
            capture_output=True,
            text=True,
        ).stdout
        for table in tables.split()
    }


def shows_what_runs():
    wait_for("the page opens", lambda: "<html" in request("GET", DASHBOARD + "/")[1])
    system = wait_for(
        "one system, up, without signing in",
        lambda: [s for s in records("systems") if s["status"] == "up"],
    )
    check("only that system", len(records("systems")) == 1)
    info = system[0]["info"]
    check("CPU, memory and uptime", {"cpu", "mp"} <= info.keys(), info)

    containers = wait_for(
        "both containers",
        lambda: len(found := records("containers")) == 2
        and {c["name"]: c for c in found},
    )
    check("the running one is up", containers["sonarr"]["status"].startswith("Up"))
    check("it has its memory", containers["sonarr"]["memory"] > 0)
    check(
        "the stopped one is listed as Exited",
        containers["radarr"]["status"].startswith("Exited"),
    )
    return system[0]["id"]


def only_shows(system):
    before = snapshot()
    check(
        "the viewer is read-only",
        records("users")[0]["role"] == "readonly" and len(records("users")) == 1,
    )
    viewer = records("users")[0]["id"]

    # The page signs itself in like this; the token must open nothing more.
    status, session = request(
        "POST", DASHBOARD + "/api/collections/users/auth-refresh", {}
    )
    check("the page gets its session", status == 200 and session["token"])
    token = session["token"]

    api = "/api/collections"
    logs = f"?system={system}&container={RUNNING}"
    refused = [
        ("PATCH", f"{api}/systems/records/{system}", {"name": "x"}),
        ("DELETE", f"{api}/systems/records/{system}", None),
        ("POST", f"{api}/systems/records", {"name": "x"}),
        ("POST", f"{api}/alerts/records", {"user": viewer, "system": system}),
        ("POST", f"{api}/user_settings/records", {"user": viewer}),
        ("POST", f"{api}/quiet_hours/records", {"user": viewer}),
        ("PATCH", f"{api}/users/records/{viewer}", {"role": "admin"}),
        ("POST", f"{api}/users/records", {"email": "x@x.xx"}),
        ("POST", f"{api}/users/auth-with-password", {}),
        ("POST", f"{api}/_superusers/auth-with-password", {}),
        ("POST", f"{api}/_superusers/auth-refresh", {}),
        ("POST", f"{api}/users/request-password-reset", {"email": VIEWER}),
        ("POST", "/api/batch", {"requests": []}),
        ("POST", "/api/beszel/user-alerts", {}),
        ("DELETE", "/api/beszel/user-alerts", {}),
        ("POST", "/api/beszel/api-keys", {}),
        ("POST", "/api/beszel/create-user", {}),
        ("POST", "/api/beszel/smart/refresh?system=" + system, None),
        ("POST", "/api/beszel/test-notification", {"url": "x"}),
        ("POST", "/api/beszel/universal-token", {"enable": 1}),
        ("GET", "/api/beszel/universal-token?enable=1&permanent=1", None),
        ("GET", "/api/beszel/agent-connect", None),
        ("GET", "/api/beszel/config-yaml", None),
        ("GET", "/api/beszel/containers/logs" + logs, None),
        ("GET", "/api/beszel/containers/info" + logs, None),
        ("GET", "//api/beszel/containers/info" + logs, None),
        ("GET", "/%61pi/beszel/config-yaml", None),
        ("GET", "/api/settings", None),
        ("GET", "/api/backups", None),
        ("GET", "/_/", None),
        ("PUT", "/", None),
    ]
    for method, path, body in refused:
        status, _ = request(method, DASHBOARD + path, body, token)
        check(f"refused: {method} {path.split('?')[0]}", status == 403, status)

    # Behind Caddy, Beszel itself refuses these too.
    for path in ("containers/logs", "containers/info"):
        status, body = request("GET", f"{HUB}/api/beszel/{path}{logs}")
        check(f"no {path} in the hub", "html" in body or status >= 400, status)
    status, _ = request("PATCH", f"{HUB}{api}/systems/records/{system}", {"name": "x"})
    check("the viewer's role cannot edit a system", status >= 400, status)

    for secret in ("fingerprints", "universal_tokens", "_superusers"):
        status, body = request("GET", f"{DASHBOARD}{api}/{secret}/records", token=token)
        check(f"no {secret}", status >= 400 or body["items"] == [], body)

    check("nothing changed", snapshot() == before)
    check(
        "Podman was only read", all(method == "GET" for method, _ in Podman.requests)
    )


def drives_come_and_go():
    def shown():
        # The newest reading the hub has of each disk.
        query = "records?sort=-created&perPage=1"
        _, body = request("GET", f"{DASHBOARD}/api/collections/system_stats/{query}")
        return set(body["items"][0]["stats"].get("efs", {}))

    wait_for("only the mounted drive is shown", lambda: shown() == {"storage"})

    (root / "mounts").write_text(f"{drives}/storage\n{drives}/storage-hdd\n")
    check("the agent ends when a drive comes", processes["agent"].wait(15) == 0)
    stop("agent")
    start_agent()
    wait_for("both drives are shown", lambda: shown() == {"storage", "storage-hdd"}, 75)


def keeps_its_data():
    before = snapshot()
    stop("hub")
    subprocess.run(
        [
            "sqlite3",
            root / "hub/beszel_data/data.db",
            "UPDATE users SET role = 'admin'",
        ],
        check=True,
    )
    start_hub()
    wait_for("the hub is back", lambda: len(records("systems")) == 1)
    after = snapshot()
    check("a restart keeps the system", after["systems"] == before["systems"])
    check("and makes the viewer read-only again", after["users"] == before["users"])


for directory in (root / "hub", root / "agent", drives / "storage", drives / "storage-hdd"):
    directory.mkdir()
(root / "mounts").write_text(f"{drives}/storage\n")
(root / "config.yml").write_text(
    "systems:\n  - name: homelab\n    host: localhost\n    port: 45876\n"
    f'    token: "test-token"\n    users:\n      - {VIEWER}\n'
)

podman = UnixServer(str(root / "podman.sock"), Podman)
threading.Thread(target=podman.serve_forever, daemon=True).start()

try:
    start("caddy", "caddy", "run", "--adapter", "caddyfile", "--config", sys.argv[1])
    start_hub()
    wait_for("the hub answers", lambda: request("GET", HUB + "/api/health")[0] == 200)
    start_agent()
    only_shows(shows_what_runs())
    drives_come_and_go()
    keeps_its_data()
    if os.environ.get("KEEP_RUNNING"):
        signal.pause()
finally:
    for name in list(processes):
        stop(name)
print("all good")
