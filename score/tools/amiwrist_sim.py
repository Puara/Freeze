#!/usr/bin/env python3
"""Stand-in for two AMIwrists and the section cues, for rehearsal without hardware.

The AMIwrist firmware sends 12.5 bundles per second to port 8000. This script
streams the same /accl and /ypr addresses at that rate, with gravity on z, and
shapes the accelerometer data into the jabs the gesture processes detect.

  amiwrist_sim.py section 3
  amiwrist_sim.py jab rh out          (also: down)
  amiwrist_sim.py descent rh
  amiwrist_sim.py elev rh 40          (degrees, held for 2 s)
  amiwrist_sim.py roll rh -90 90 6    (sweep from -90 to 90 degrees over 6 s)
  amiwrist_sim.py panic

The phone commands stand in for one phone through puara-server (UDP 9002,
m/s² with gravity, orientation as alpha, beta, gamma). Switch score to it with
the "puara-server" toggle of the Input process, or with `input puara`.

  amiwrist_sim.py input puara         (also: amiwrist)
  amiwrist_sim.py phone hand lh       (touch the left half of the screen, also: rh)
  amiwrist_sim.py phone jab out       (also: down)
  amiwrist_sim.py phone descent
  amiwrist_sim.py phone elev 40
  amiwrist_sim.py phone roll -90 90 6
"""

from __future__ import annotations

import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from osc import Sender  # noqa: E402

WRIST_PORT = 8000
CUE_PORT = 9000
PHONE_PORT = 9002
PHONE_PREFIX = "/puara/audience/0"
G = 9.81
REGIONS = {"lh": 0, "rh": 1}
RATE = 12.5
IDS = {"rh": "AMIWrist_001", "lh": "AMIWrist_002"}
JABS = {
    "out": (1, [0.0, 3.0, -1.0, 0.0]),
    "down": (2, [0.0, -2.0, 2.0, 0.0]),
}


class Wrist:
    def __init__(self, sender: Sender, hand: str):
        self.sender = sender
        self.prefix = "/" + IDS[hand]
        self.ypr = [0.0, 0.0, 0.0]

    def frame(self, accl=(0.0, 0.0, 1.0)) -> None:
        self.sender.send(WRIST_PORT, self.prefix + "/accl", *[float(v) for v in accl])
        self.sender.send(WRIST_PORT, self.prefix + "/ypr", *[float(v) for v in self.ypr])
        time.sleep(1 / RATE)

    def rest(self, seconds: float) -> None:
        for _ in range(max(1, int(seconds * RATE))):
            self.frame()

    def jab(self, kind: str) -> None:
        axis, shape = JABS[kind]
        for v in shape:
            a = [0.0, 0.0, 1.0]
            a[axis] += v
            self.frame(a)
        self.rest(0.6)

    def elev(self, degrees: float, seconds: float = 2.0) -> None:
        self.ypr[1] = degrees
        self.rest(seconds)

    def descent(self) -> None:
        self.elev(50, 1.0)
        self.elev(-50, 1.0)

    def roll(self, start: float, end: float, seconds: float) -> None:
        steps = max(2, int(seconds * RATE))
        for i in range(steps):
            self.ypr[2] = start + (end - start) * i / (steps - 1)
            self.frame()


class Phone(Wrist):
    """One phone through puara-server, standing for the hand its screen selects."""

    def __init__(self, sender: Sender):
        self.sender = sender
        self.prefix = PHONE_PREFIX
        self.ypr = [0.0, 0.0, 0.0]

    def frame(self, accl=(0.0, 0.0, 1.0)) -> None:
        self.sender.send(PHONE_PORT, self.prefix + "/accel", *[float(v) * G for v in accl])
        self.sender.send(PHONE_PORT, self.prefix + "/orientation", *[float(v) for v in self.ypr])
        time.sleep(1 / RATE)

    def hand(self, hand: str) -> None:
        self.sender.send(PHONE_PORT, self.prefix + "/region", REGIONS[hand])
        time.sleep(0.15)
        self.sender.send(PHONE_PORT, self.prefix + "/region", -1)
        time.sleep(0.15)


def main(argv: list[str]) -> int:
    if not argv:
        print(__doc__)
        return 1
    sender = Sender()
    cmd = argv[0]
    if cmd == "section":
        sender.send(CUE_PORT, "/section", int(argv[1]))
    elif cmd == "panic":
        sender.send(CUE_PORT, "/panic")
    elif cmd == "input":
        sender.send(CUE_PORT, "/cmd", "input", argv[1])
    elif cmd == "phone":
        phone, sub = Phone(sender), argv[1]
        if sub == "hand":
            phone.hand(argv[2])
        elif sub == "jab":
            phone.jab(argv[2])
        elif sub == "descent":
            phone.descent()
        elif sub == "elev":
            phone.elev(float(argv[2]))
        elif sub == "roll":
            phone.roll(float(argv[2]), float(argv[3]), float(argv[4]))
        else:
            print(__doc__)
            return 1
    elif cmd == "jab":
        Wrist(sender, argv[1]).jab(argv[2])
    elif cmd == "descent":
        Wrist(sender, argv[1]).descent()
    elif cmd == "elev":
        Wrist(sender, argv[1]).elev(float(argv[2]))
    elif cmd == "roll":
        Wrist(sender, argv[1]).roll(float(argv[2]), float(argv[3]), float(argv[4]))
    else:
        print(__doc__)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
