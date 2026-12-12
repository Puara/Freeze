#!/usr/bin/env python3
"""Print what freeze.score reports on UDP 9001 (the conductor log and the section cues)."""

from __future__ import annotations

import socket
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from osc import decode  # noqa: E402


def main() -> int:
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 9001
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.bind(("0.0.0.0", port))
    print(f"listening on UDP {port}", flush=True)
    while True:
        data = sock.recv(65536)
        for address, args in decode(data):
            print(time.strftime("%H:%M:%S"), address, *args, flush=True)


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except KeyboardInterrupt:
        pass
