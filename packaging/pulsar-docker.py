"""Local Docker readout. Only operator-listed exact names can change state."""
import json
import os
import re
import socketserver
import subprocess

ALLOWED = set(os.getenv("PULSAR_DOCKER_ALLOW", "").split(","))


def docker(*args, timeout=3):
    return subprocess.run(["/usr/bin/docker", *args], capture_output=True, text=True,
                          check=True, timeout=timeout).stdout


def containers():
    lines = docker("ps", "-a", "--no-trunc", "--format",
                   "{{.ID}}\t{{.Names}}\t{{.State}}\t{{.Image}}").splitlines()
    result = {}
    for line in lines:
        ident, name, state, image = line.split("\t", 3)
        result[name] = dict(id=ident, name=name, state=state, image=image[:96],
                            allowed=name in ALLOWED)
    return result


def respond(request):
    rows = containers()
    verb = request.get("action")
    if verb != "list":
        name = request.get("name")
        if (verb not in ("start", "stop", "restart") or not isinstance(name, str)
                or name not in rows or name not in ALLOWED
                or not re.fullmatch("[a-zA-Z0-9][a-zA-Z0-9_.-]*", name)):
            return {"error": "未授权该容器操作"}
        docker(verb, rows[name]["id"], timeout=12)
        rows = containers()
    running = [r for r in rows.values() if r["state"] == "running"]
    if running:
        try:
            stats = docker("stats", "--no-stream", "--format",
                           "{{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}",
                           *[r["id"] for r in running[:64]], timeout=4)
            for line in stats.splitlines():
                name, cpu, mem = line.split("\t")
                if name in rows:
                    rows[name].update(cpu=cpu, memory=mem.split(" / ")[0])
        except (subprocess.SubprocessError, ValueError):
            pass
    engine = {}
    try:
        version, storage, images = docker("info", "--format",
            "{{.ServerVersion}} {{.Driver}} {{.Images}}", timeout=2).split()
        engine = dict(version=version.split("+")[0], storage=storage, images=int(images))
    except (subprocess.SubprocessError, ValueError):
        pass
    ordered = sorted(rows.values(), key=lambda r: (r["state"] != "running", r["name"]))
    return {**engine, "containers": [{k: v for k, v in r.items() if k != "id"} for r in ordered[:64]],
            "running": len(running), "total": len(rows)}


class Handler(socketserver.StreamRequestHandler):
    def handle(self):
        self.connection.settimeout(2)
        try:
            request = json.loads(self.rfile.readline(512))
            if not isinstance(request, dict):
                return
            result = respond(request)
        except (ValueError, OSError, subprocess.SubprocessError):
            result = {"error": "Docker 不可用或操作失败"}
        self.wfile.write(json.dumps(result, ensure_ascii=False).encode() + b"\n")


if __name__ == "__main__":
    path = "/run/pulsar-docker/api.sock"
    if os.path.exists(path):
        os.unlink(path)
    os.umask(0o117)
    with socketserver.UnixStreamServer(path, Handler) as server:
        server.serve_forever()
