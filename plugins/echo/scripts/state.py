#!/usr/bin/env python3
"""Reads and writes echo's state.json for state.sh.

Usage: state.py STATE_FILE COMMAND [ARGS...]

Every value arrives as an argument and is only ever treated as data.
"""

import json
import os
import sys
import tempfile


def load(path):
    with open(path) as f:
        return json.load(f)


def save(path, state):
    """Write to a temporary file and rename it, so a crash can't leave half a file."""
    fd, temp_path = tempfile.mkstemp(dir=os.path.dirname(path) or ".", prefix=".state-", suffix=".tmp")
    try:
        with os.fdopen(fd, "w") as f:
            json.dump(state, f, indent=2)
        os.replace(temp_path, path)
    except BaseException:
        if os.path.exists(temp_path):
            os.unlink(temp_path)
        raise


def get_provider(path, kind):
    print(load(path).get("providers", {}).get(kind, ""))


def set_provider(path, kind, provider):
    state = load(path)
    state.setdefault("providers", {})[kind] = provider
    save(path, state)


def get_server(path, provider):
    print(json.dumps(load(path).get("servers", {}).get(provider, {})))


def set_server(path, provider, pid, port, status):
    state = load(path)
    state.setdefault("servers", {})[provider] = {"pid": int(pid), "port": int(port), "status": status}
    save(path, state)


def remove_server(path, provider):
    state = load(path)
    if state.get("servers", {}).pop(provider, None) is not None:
        save(path, state)


def get_running_servers(path):
    servers = load(path).get("servers", {})
    print(" ".join(k for k, v in servers.items() if v.get("status") == "running"))


def set_model(path, provider, downloaded, size, model_path):
    state = load(path)
    state.setdefault("models", {})[provider] = {
        "downloaded": downloaded.lower() == "true", "size": size, "path": model_path}
    save(path, state)


def has_model(path, provider):
    print(load(path).get("models", {}).get(provider, {}).get("downloaded", False))


COMMANDS = {f.__name__: f for f in (
    get_provider, set_provider, get_server, set_server, remove_server,
    get_running_servers, set_model, has_model)}


def main():
    if len(sys.argv) < 3 or sys.argv[2] not in COMMANDS:
        sys.exit(__doc__)
    try:
        COMMANDS[sys.argv[2]](sys.argv[1], *sys.argv[3:])
    except Exception as e:
        sys.exit(f"Error in {sys.argv[2]}: {e}")


if __name__ == "__main__":
    main()
