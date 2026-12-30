"""Prefer iPhone 17 Pro Max, then an available iPhone on the newest installed runtime."""
import json
import sys


def select(devices):
    choices = []
    for runtime, sims in devices.items():
        if ".iOS-" not in runtime:
            continue
        version = tuple(int(v) for v in runtime.split(".iOS-")[-1].split("-") if v.isdigit())
        if version < (17,):
            continue
        for sim in sims:
            name = sim["name"]
            if name.startswith("iPhone") and sim.get("isAvailable", False):
                choices.append((name == "iPhone 17 Pro Max", version, name, sim["udid"]))
    return max(choices)[-1] if choices else ""


if __name__ == "__main__":
    print(select(json.load(sys.stdin)["devices"]))
