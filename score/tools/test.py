#!/usr/bin/env python3
"""Headless end-to-end test of freeze.score.

Starts score without a window or sound card, plays the document, performs the
piece with the simulated wrists, and checks what the conductor reports on
freeze:/log (UDP 9001). Every process of the engine runs during the test, so a
plug-in that crashes or a Faust program that fails also fails the test.
"""

from __future__ import annotations

import os
import signal
import socket
import subprocess
import sys
import threading
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from amiwrist_sim import CUE_PORT, Phone, Wrist  # noqa: E402
from osc import Sender, decode  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
BUILD = ROOT / "build"
SCORE = os.environ.get("SCORE", str(Path.home() / "Applications/ossia.score-master-linux-x86_64-edu.AppImage"))
LOG_PORT = 9001


class Log:
    def __init__(self):
        self.entries: list[list] = []
        self.lock = threading.Lock()
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.sock.bind(("127.0.0.1", LOG_PORT))
        self.sock.settimeout(0.2)
        self.running = True
        threading.Thread(target=self.listen, daemon=True).start()

    def listen(self) -> None:
        while self.running:
            try:
                data = self.sock.recv(65536)
            except socket.timeout:
                continue
            for address, args in decode(data):
                if address == "/log":
                    with self.lock:
                        self.entries.append(args)
                    print("    log", args, flush=True)

    def mark(self) -> int:
        with self.lock:
            return len(self.entries)

    def wait(self, since: int, *prefix, timeout: float = 5.0) -> bool:
        end = time.time() + timeout
        while time.time() < end:
            with self.lock:
                for entry in self.entries[since:]:
                    if matches(entry, prefix):
                        return True
            time.sleep(0.05)
        return False


def matches(entry: list, prefix: tuple) -> bool:
    if len(entry) < len(prefix):
        return False
    for got, want in zip(entry, prefix):
        if isinstance(want, (int, float)) and not isinstance(want, bool):
            try:
                if abs(float(got) - want) > 1e-6:
                    return False
            except (TypeError, ValueError):
                return False
        elif str(got) != str(want):
            return False
    return True


def start_score() -> subprocess.Popen:
    env = dict(os.environ, APPIMAGELAUNCHER_DISABLE="1", XDG_CONFIG_HOME=str(BUILD / "config"), QT_QPA_PLATFORM="offscreen", SCORE_AUDIO_BACKEND="dummy")
    out = open(BUILD / "test-score.log", "w")
    return subprocess.Popen(
        [SCORE, "--no-restore", "--no-opengl", "--script", str(ROOT / "tools/play.js"), str(ROOT / "freeze.score")],
        env=env, stdout=out, stderr=subprocess.STDOUT, start_new_session=True,
    )


def stop_score(score: subprocess.Popen) -> None:
    if score.poll() is None:
        os.killpg(score.pid, signal.SIGTERM)
        try:
            score.wait(10)
        except subprocess.TimeoutExpired:
            os.killpg(score.pid, signal.SIGKILL)
    marker = "--script " + str(ROOT / "tools/play.js")
    subprocess.run(["pkill", "-f", "--", marker], check=False)


def main() -> int:
    log = Log()
    score = start_score()
    cues = Sender()
    rh, lh = Wrist(cues, "rh"), Wrist(cues, "lh")
    failures = []

    def step(name, action, *expect, timeout=5.0):
        print(f"- {name}", flush=True)
        since = log.mark()
        if action:
            action()
        for prefix in expect:
            if score.poll() is not None:
                failures.append(f"{name}: score exited with code {score.returncode}")
                return
            if not log.wait(since, *prefix, timeout=timeout):
                failures.append(f"{name}: no {list(prefix)}")

    def absent(name, action, prefix, wait=1.5):
        print(f"- {name}", flush=True)
        since = log.mark()
        action()
        if log.wait(since, *prefix, timeout=wait):
            failures.append(f"{name}: unexpected {list(prefix)}")

    def section(n):
        return lambda: cues.send(CUE_PORT, "/section", n)

    try:
        step("score starts and plays", None, ("conductor", "ready"), ("input", "amiwrist"), ("section", 1), timeout=90)
        if failures:
            return report(failures)
        rh.rest(1.0)
        lh.rest(0.5)
        step("S1 right jab out freezes buffer 1", lambda: rh.jab("out"), ("rh", "jab", 1, 1), ("b1", "freeze"))
        step("S1 second jab out refreezes buffer 1", lambda: rh.jab("out"), ("b1", "freeze"))
        step("S1 right jab down chokes buffer 1", lambda: rh.jab("down"), ("rh", "jab", 2, -1), ("b1", "choke"))
        step("S2 starts the granulator", section(2), ("section", 2))
        step("S2 left jab out freezes buffer 2", lambda: lh.jab("out"), ("b2", "freeze"))
        step("S2 left jab down chokes buffer 2", lambda: lh.jab("down"), ("b2", "choke"))
        step("S3", section(3), ("section", 3))
        step("S3 right jab out freezes buffer 1", lambda: rh.jab("out"), ("b1", "freeze"))
        step("S3 right descent starts the fallaway", rh.descent, ("rh", "descent"), ("b1", "fallaway"))
        step("S3 fallaway ends al niente", None, ("b1", "choke"), timeout=10)
        step("S3 left jab out starts the bass", lambda: lh.jab("out"), ("b3", "freeze"), ("bass", "partials", 3))
        step("S4 bass pitch wanders", section(4), ("section", 4), ("bass", "ratio"))
        step("S4 right jab out opens the upper harmonizer", lambda: rh.jab("out"), ("b4", "freeze"), ("upper", "partials"))
        step("S4 right jab down closes it", lambda: rh.jab("down"), ("b4", "choke"))
        step("S5", section(5), ("section", 5), ("b4", "freeze"))
        step("S5 rotation to the right opens 12 partials", lambda: rh.roll(-90, 90, 4), ("upper", "count", 12))
        step("S5 rotation back to 1 draws a new series", lambda: rh.roll(90, -90, 4), ("upper", "count", 1))
        step("S6 coda swells", section(6), ("section", 6), ("coda", "swell"))
        step("panic", lambda: cues.send(CUE_PORT, "/panic"), ("panic",))
        step("cmd stands in for a gesture", lambda: (cues.send(CUE_PORT, "/section", 1), time.sleep(0.3), cues.send(CUE_PORT, "/cmd", "rh", "jabout")), ("cmd", "rh", "jabout"), ("b1", "freeze"))
        phone = Phone(cues)
        step("switch to puara-server", lambda: cues.send(CUE_PORT, "/cmd", "input", "puara"), ("input", "puara-server"))
        phone.rest(0.5)
        step("left half of the screen picks the left hand", lambda: phone.hand("lh"), ("phone", "lh"))
        step("S2", section(2), ("section", 2))
        step("S2 phone jab out as left hand freezes buffer 2", lambda: phone.jab("out"), ("lh", "jab", 1, 1), ("b2", "freeze"))
        absent("S2 the right wrist is ignored", lambda: rh.jab("out"), ("rh", "jab"))
        step("right half of the screen picks the right hand", lambda: phone.hand("rh"), ("phone", "rh"))
        step("S3", section(3), ("section", 3))
        step("S3 phone jab out as right hand freezes buffer 1", lambda: phone.jab("out"), ("rh", "jab", 1, 1), ("b1", "freeze"))
        step("S3 phone descent starts the fallaway", phone.descent, ("rh", "descent"), ("b1", "fallaway"))
        step("switch back to the AMIwrists", lambda: cues.send(CUE_PORT, "/cmd", "input", "amiwrist"), ("input", "amiwrist"))
        absent("S3 the phone is ignored", lambda: phone.jab("out"), ("rh", "jab"))
        step("S3 right wrist jab out works again", lambda: rh.jab("out"), ("rh", "jab", 1, 1))
        if score.poll() is not None:
            failures.append(f"score exited with code {score.returncode}")
    finally:
        log.running = False
        stop_score(score)
    return report(failures)


def report(failures: list[str]) -> int:
    if failures:
        print("TEST FAILED")
        for f in failures:
            print("  " + f)
        return 1
    print("TEST OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
