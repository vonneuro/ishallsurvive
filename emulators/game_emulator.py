"""Owned, loopback-only emulator process launched by the Godot development game.

Uses an OS-assigned port so an older manually started service cannot mask new
models. The ready file is published only after the socket is listening.
"""
import argparse
import json
import os
from pathlib import Path

from vn_hal.volt_service import make_server


def parent_alive(pid):
    if os.name != "posix":
        return True  # Godot explicitly terminates its owned process on exit.
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        pass
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ready-file", type=Path, required=True)
    parser.add_argument("--parent-pid", type=int, required=True)
    args = parser.parse_args()
    if args.parent_pid <= 0:
        parser.error("parent PID must be positive")
    temporary = args.ready_file.with_suffix(".tmp")
    try:
        with make_server(0) as server:
            server.timeout = 0.5
            temporary.write_text(json.dumps({"port": server.server_port, "pid": os.getpid()}))
            temporary.replace(args.ready_file)
            print(f"Game VOLT emulator ready on localhost:{server.server_port} (software only)", flush=True)
            while parent_alive(args.parent_pid):
                server.handle_request()
    finally:
        args.ready_file.unlink(missing_ok=True)
        temporary.unlink(missing_ok=True)


if __name__ == "__main__":
    main()
