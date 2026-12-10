#!/usr/bin/env bash
# Prints the UDID of the newest iOS 26+ iPhone simulator (preferring the Pro models used for screenshots).
set -euo pipefail
xcrun simctl list devices available -j | python3 -c '
import json, re, sys
devices = json.load(sys.stdin)["devices"]
def version(rt):
    m = re.search(r"iOS-(\d+)-(\d+)", rt)
    return (int(m.group(1)), int(m.group(2))) if m else (0, 0)
runtimes = sorted((rt for rt, ds in devices.items() if "iOS" in rt and any(d["name"].startswith("iPhone") for d in ds)),
                  key=version)
if not runtimes or version(runtimes[-1])[0] < 26:
    sys.exit("No iOS 26+ simulator runtime available")
rt = runtimes[-1]
phones = [d for d in devices[rt] if d["name"].startswith("iPhone")]
preferred = ["iPhone 18 Pro Max", "iPhone 17 Pro Max", "iPhone 18 Pro", "iPhone 17 Pro", "iPhone 16 Pro Max"]
phones.sort(key=lambda d: preferred.index(d["name"]) if d["name"] in preferred else len(preferred))
phone = phones[0]
print(phone["udid"])
print("Using", phone["name"], rt, file=sys.stderr)
'
