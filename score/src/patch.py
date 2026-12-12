#!/usr/bin/env python3
"""Second build stage: what score's script API cannot do yet.

score writes devices without the nodes added by Score.createAddress in the same
script, and a VST3 plug-in with more parameters than score's cutoff gets no
control inlets. This stage adds both to the document saved by build.js, wires
the conductor to the Hasegawa controls, and lays out the engine graph.
"""

from __future__ import annotations

import copy
import json
import sys
from pathlib import Path

VST3_CONTROL_UUID = "82b24dd8-fbc0-43a6-adfa-7bb29ca48660"
MARKER = "freeze:"
RIGHT_HAND = "AMIWrist_001"
LEFT_HAND = "AMIWrist_002"

HASEGAWA_LOW, HASEGAWA_HIGH, HASEGAWA_STOP, HASEGAWA_MIX = 36, 37, 38, 39
HARMONIZERS = {
    "harmonizer-bass": ("hb", 4),
    "harmonizer-upper": ("hu", 12),
}

AUDIO_PROTOCOL = "2835e6da-9b55-4029-9802-e1c817acbdc1"
KIT_BUS = "kit"

LAYOUT = {
    "conductor": (20, 20),
    "jab-rh": (300, 20),
    "jab-lh": (580, 20),
    "descent-rh": (860, 20),
    "kit-mix": (20, 240),
    "kit-bus": (20, 420),
    "bass": (20, 600),
    "buffer1": (300, 180),
    "buffer2": (300, 320),
    "buffer4": (300, 460),
    "buffer3": (300, 600),
    "granulator": (580, 320),
    "harmonizer-upper": (580, 460),
    "harmonizer-bass": (580, 600),
    "fader1": (860, 180),
    "fader4": (860, 460),
    "fader3": (860, 600),
    "master": (1120, 380),
}

LABELS = {
    "conductor": "Conductor",
    "jab-rh": "Jab right hand",
    "jab-lh": "Jab left hand",
    "descent-rh": "Descent right hand",
    "kit-mix": "Kit mix",
    "kit-bus": "Kit bus",
    "fader1": "Fader 1",
    "fader3": "Fader 3",
    "fader4": "Fader 4",
}

SECTION_LABELS = {
    "Engine": "Engine (always on)",
    "S1_Freeze": "1 Freeze",
    "S2_Granulation": "2 Granulation",
    "S3_Fallaway_Bass": "3 Fallaway and bass",
    "S4_Virtual_fundamental": "4 Virtual fundamental",
    "S5_Rotation": "5 Rotation",
    "S6_Coda": "6 Coda",
}


def node(name: str, value: dict) -> dict:
    return {
        "Address": {
            "ioType": "<->",
            "ClipMode": "Free",
            "RepetitionFilter": False,
            "Value": value,
            "Domain": {},
            "Name": name,
        }
    }


def group(name: str, children: list[dict]) -> dict:
    return {
        "Address": {
            "ClipMode": "Free",
            "RepetitionFilter": False,
            "Value": {},
            "Domain": {},
            "Name": name,
        },
        "Children": children,
    }


def wrist(name: str) -> dict:
    vec = {"Vec3f": [0.0, 0.0, 0.0]}
    return group(
        name,
        [
            node("accl", vec),
            node("gyro", vec),
            node("ypr", vec),
            node("jab", vec),
            node("shake", vec),
            node("roll", {"Float": 0.0}),
            node("tilt", {"Float": 0.0}),
            node("button", {"Int": 0}),
            node("count", {"Int": 0}),
            node("tap", {"Int": 0}),
            node("dtap", {"Int": 0}),
            node("ttap", {"Int": 0}),
            node("time", {"Int": 0}),
        ],
    )


def virtual_port(name: str, channels: int) -> dict:
    port = node(name, {})
    port["Address"]["Extended"] = {"audio-kind": "virtual", "audio-channels": channels}
    return port


def add_audio_bus(doc: dict) -> None:
    for plugin in doc["Plugins"]:
        if "RootNode" not in plugin:
            continue
        devices = plugin.setdefault("Children", [])
        audio = next((d for d in devices if d.get("Device", {}).get("Name") == "audio"), None)
        if audio is None:
            audio = {"Device": {"Name": "audio", "Protocol": AUDIO_PROTOCOL}, "Children": []}
            devices.insert(0, audio)
        children = audio.setdefault("Children", [])
        children[:] = [c for c in children if c["Address"]["Name"] != KIT_BUS]
        children.append(virtual_port(KIT_BUS, 2))
        return
    sys.exit("patch: device explorer not found")


def add_device_nodes(doc: dict) -> None:
    trees = {
        "amiwrist": [wrist(RIGHT_HAND), wrist(LEFT_HAND)],
        "freeze": [
            node("section", {"Int": 0}),
            node("panic", {"Impulse": None}),
            node("cmd", {"Tuple": []}),
            node("log", {"Tuple": []}),
        ],
    }
    found = set()
    for plugin in doc["Plugins"]:
        for device in plugin.get("Children", []):
            name = device.get("Device", {}).get("Name")
            if name in trees:
                device["Children"] = trees[name]
                found.add(name)
    missing = set(trees) - found
    if missing:
        sys.exit(f"patch: devices not found: {sorted(missing)}")


def walk(obj):
    if isinstance(obj, dict):
        yield obj
        for value in obj.values():
            yield from walk(value)
    elif isinstance(obj, list):
        for value in obj:
            yield from walk(value)


def find_processes(doc: dict) -> dict[str, dict]:
    found = {}
    for obj in walk(doc["Document"]):
        comment = obj.get("Metadata", {}).get("Comment", "") if "uuid" in obj else ""
        if comment.startswith(MARKER):
            found[comment[len(MARKER):]] = obj
    return found


def find_interval(doc: dict, name: str) -> dict:
    for obj in walk(doc["Document"]):
        if obj.get("ObjectName") == "Scenario::IntervalModel" and obj.get("Metadata", {}).get("ScriptingName") == name:
            return obj
    sys.exit(f"patch: interval {name} not found")


def exposed(title: str) -> str:
    return title.lower().replace("/", "_")


def hasegawa_controls(proc: dict, partials: int) -> dict[str, int]:
    controls = [(f"Partial {k}", 3 * (k - 1), 0.0) for k in range(1, partials + 1)]
    controls += [
        ("Low Harm", HASEGAWA_LOW, 12 / 33),
        ("High Harm", HASEGAWA_HIGH, 1.0),
        ("Stop All", HASEGAWA_STOP, 0.0),
        ("Dry/Wet", HASEGAWA_MIX, 0.0),
    ]
    audio = [p for p in proc["Inlets"] if p["uuid"] != VST3_CONTROL_UUID]
    next_id = max(p["id"] for p in proc["Inlets"]) + 1
    ids = {}
    inlets = list(audio)
    for title, fx, value in controls:
        inlets.append(
            {
                "uuid": VST3_CONTROL_UUID,
                "ObjectName": "Inlet",
                "id": next_id,
                "Hidden": True,
                "Custom": title,
                "Exposed": exposed(title),
                "FxNum": fx,
                "Value": value,
            }
        )
        ids[title] = next_id
        next_id += 1
    proc["Inlets"] = inlets
    return ids


def port_path(template: list[dict], proc: dict, kind: str, port_id: int) -> list[dict]:
    path = copy.deepcopy(template[:-2])
    path.append({"ObjectName": proc["ObjectName"], "ObjectId": proc["id"]})
    path.append({"ObjectName": kind, "ObjectId": port_id})
    return path


def wire_harmonizers(doc: dict, procs: dict[str, dict]) -> int:
    cables = doc["Document"]["Cables"]
    conductor = procs["conductor"]
    template = next(
        (c["Source"] for c in cables if c["Source"][-2] == {"ObjectName": conductor["ObjectName"], "ObjectId": conductor["id"]}),
        None,
    )
    if template is None:
        sys.exit("patch: no conductor cable to copy a path from")
    outlets = {p["Custom"]: p["id"] for p in conductor["Outlets"]}
    next_id = max((c["id"] for c in cables), default=0) + 1
    added = 0
    for marker, (prefix, partials) in HARMONIZERS.items():
        proc = procs[marker]
        ids = hasegawa_controls(proc, partials)
        pairs = [(f"{prefix} partial {k}", f"Partial {k}") for k in range(1, partials + 1)]
        pairs += [
            (f"{prefix} low", "Low Harm"),
            (f"{prefix} high", "High Harm"),
            (f"{prefix} stop", "Stop All"),
            (f"{prefix} mix", "Dry/Wet"),
        ]
        for outlet, inlet in pairs:
            if outlet not in outlets:
                sys.exit(f"patch: conductor has no outlet '{outlet}'")
            cables.append(
                {
                    "ObjectName": "Process::Cable",
                    "id": next_id,
                    "Type": 0,
                    "Source": port_path(template, conductor, "Outlet", outlets[outlet]),
                    "Sink": port_path(template, proc, "Inlet", ids[inlet]),
                }
            )
            next_id += 1
            added += 1
    return added


def layout(doc: dict, procs: dict[str, dict]) -> None:
    for marker, (x, y) in LAYOUT.items():
        procs[marker]["Pos"] = [float(x), float(y)]
    for marker, label in LABELS.items():
        procs[marker]["Metadata"]["Label"] = label
    engine = find_interval(doc, "Engine")
    for slot in engine.get("SmallViewRack", []):
        slot["Height"] = 760.0
        slot["Nodal"] = True
    engine["NodalSlotHeight"] = 760.0
    for name, label in SECTION_LABELS.items():
        find_interval(doc, name)["Metadata"]["Label"] = label


def main() -> int:
    src, dst = Path(sys.argv[1]), Path(sys.argv[2])
    doc = json.loads(src.read_text())
    procs = find_processes(doc)
    expected = set(LAYOUT)
    if set(procs) != expected:
        sys.exit(f"patch: processes found {sorted(procs)}, expected {sorted(expected)}")
    add_device_nodes(doc)
    add_audio_bus(doc)
    added = wire_harmonizers(doc, procs)
    layout(doc, procs)
    dst.write_text(json.dumps(doc, indent=1, ensure_ascii=False))
    print(f"patch: {len(procs)} processes, {added} harmonizer cables, {len(doc['Document']['Cables'])} cables in total")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
