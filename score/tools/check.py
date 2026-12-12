#!/usr/bin/env python3
"""Compare the patched document with the one score saved after reloading it.

A cable or a control that score could not resolve on load is dropped silently,
so the counts before and after the reload are the test.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

MARKER = "freeze:"
VST3_CONTROL_UUID = "82b24dd8-fbc0-43a6-adfa-7bb29ca48660"


def walk(obj):
    if isinstance(obj, dict):
        yield obj
        for value in obj.values():
            yield from walk(value)
    elif isinstance(obj, list):
        for value in obj:
            yield from walk(value)


def summary(path: Path) -> dict:
    doc = json.loads(path.read_text())
    procs = {}
    for obj in walk(doc["Document"]):
        comment = obj.get("Metadata", {}).get("Comment", "") if "uuid" in obj else ""
        if comment.startswith(MARKER):
            procs[comment[len(MARKER):]] = {
                "label": obj["Metadata"].get("Label", ""),
                "inlets": len(obj.get("Inlets", [])),
                "outlets": len(obj.get("Outlets", [])),
                "vst_controls": sum(1 for p in obj.get("Inlets", []) if p.get("uuid") == VST3_CONTROL_UUID),
                "addresses": sorted(p["Address"] for p in obj.get("Inlets", []) + obj.get("Outlets", []) if p.get("Address")),
            }
    devices = {}
    for plugin in doc["Plugins"]:
        for device in plugin.get("Children", []):
            devices[device["Device"]["Name"]] = sum(1 for o in walk(device.get("Children", [])) if "Address" in o)
    return {"cables": len(doc["Document"]["Cables"]), "processes": procs, "devices": devices}


def main() -> int:
    before, after = summary(Path(sys.argv[1])), summary(Path(sys.argv[2]))
    problems = []
    if before["cables"] != after["cables"]:
        problems.append(f"cables {before['cables']} -> {after['cables']}")
    for name, info in before["processes"].items():
        other = after["processes"].get(name)
        if other is None:
            problems.append(f"{name} missing after reload")
            continue
        for key in ("inlets", "outlets", "vst_controls", "addresses"):
            if info[key] != other[key]:
                problems.append(f"{name} {key}: {info[key]} -> {other[key]}")
        if other["label"] == "Dead VST":
            problems.append(f"{name} did not load its plug-in")
    for name, count in before["devices"].items():
        if after["devices"].get(name) != count:
            problems.append(f"device {name} nodes {count} -> {after['devices'].get(name)}")
    print(f"check: {after['cables']} cables, {len(after['processes'])} processes, devices {after['devices']}")
    for name in sorted(after["processes"]):
        info = after["processes"][name]
        print(f"  {name:18} {info['label']:20} in={info['inlets']:2} out={info['outlets']:2} vst-controls={info['vst_controls']}")
    if problems:
        print("check FAILED:")
        for p in problems:
            print("  " + p)
        return 1
    print("check OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
