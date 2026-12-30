"""Is there enough unreserved CPU in the cluster for Nordvik? Prints the reason and exits 1 when there is not."""
import json, subprocess, sys
from collections import Counter

NEED = 700      # millicores: Nordvik's own pods, the four agents and the short set-up jobs

def get(*a): return json.loads(subprocess.run(["kubectl", "--context", sys.argv[1], "--request-timeout=30s", "get", *a, "-o", "json"], capture_output=True, text=True, check=True).stdout)["items"]
def milli(v): return float(v[:-1]) if v.endswith("m") else float(v) * 1000

room = sum(milli(n["status"]["allocatable"]["cpu"]) for n in get("nodes")); waiting = Counter()
for p in get("pods", "-A"):
    m = p["metadata"]
    if p["status"]["phase"] in ("Succeeded", "Failed") or not p["spec"].get("nodeName"): continue
    if m["namespace"].startswith(("rental-", "dp-default-nordvik-")): continue      # what Nordvik already holds counts as room
    room -= sum(milli(c.get("resources", {}).get("requests", {}).get("cpu", "0")) for c in p["spec"]["containers"])
    if p["status"]["phase"] == "Pending": waiting[m["namespace"]] += 1
if room < NEED:
    print(f"only {room:.0f}m CPU is free for Nordvik, it needs about {NEED}m: other demos in this cluster have reserved the rest."
          + (" Pods that hold CPU without running: " + ", ".join(f"{n} in {ns}" for ns, n in waiting.items()) + "." if waiting else "") + " See docs/RUNBOOK.md, \"CPU is full\"")
    sys.exit(1)
