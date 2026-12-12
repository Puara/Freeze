"""Minimal OSC 1.0 encoder and decoder (standard library only)."""

from __future__ import annotations

import socket
import struct


def _pad(b: bytes) -> bytes:
    return b + b"\0" * (4 - len(b) % 4)


def _string(s: str) -> bytes:
    return _pad(s.encode())


def encode(address: str, *args) -> bytes:
    tags, data = ",", b""
    for a in args:
        if isinstance(a, bool):
            tags += "T" if a else "F"
        elif isinstance(a, int):
            tags += "i"
            data += struct.pack(">i", a)
        elif isinstance(a, float):
            tags += "f"
            data += struct.pack(">f", a)
        else:
            tags += "s"
            data += _string(str(a))
    return _string(address) + _string(tags) + data


def _read_string(b: bytes, i: int) -> tuple[str, int]:
    end = b.index(b"\0", i)
    return b[i:end].decode(errors="replace"), (end // 4 + 1) * 4


def decode(b: bytes) -> list[tuple[str, list]]:
    if b.startswith(b"#bundle"):
        out, i = [], 16
        while i < len(b):
            (size,) = struct.unpack(">i", b[i:i + 4])
            out += decode(b[i + 4:i + 4 + size])
            i += 4 + size
        return out
    address, i = _read_string(b, 0)
    if i >= len(b):
        return [(address, [])]
    tags, i = _read_string(b, i)
    args = []
    for t in tags[1:]:
        if t == "i":
            args.append(struct.unpack(">i", b[i:i + 4])[0])
            i += 4
        elif t == "f":
            args.append(round(struct.unpack(">f", b[i:i + 4])[0], 4))
            i += 4
        elif t == "h":
            args.append(struct.unpack(">q", b[i:i + 8])[0])
            i += 8
        elif t == "d":
            args.append(struct.unpack(">d", b[i:i + 8])[0])
            i += 8
        elif t == "s":
            s, i = _read_string(b, i)
            args.append(s)
        elif t in "TF":
            args.append(t == "T")
        elif t in "N[]I":
            continue
        else:
            args.append(f"?{t}")
    return [(address, args)]


class Sender:
    def __init__(self, host: str = "127.0.0.1"):
        self.host = host
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)

    def send(self, port: int, address: str, *args) -> None:
        self.sock.sendto(encode(address, *args), (self.host, port))
