#!/usr/bin/env python3
"""The repository is public. Runs before every commit and push: no value from .env, nothing that looks like a key, no
personal e-mail address or home folder, and no former company name may be in a tracked file or in the history to be pushed.
usage: tools/scan_secrets.py [--history]"""
import os, re, subprocess, sys

os.chdir(subprocess.check_output(["git", "rev-parse", "--show-toplevel"], text=True).strip())
OPEN = ("_URL", "_IMAGE", "_CHART", "_MODEL", "_VERSION", "_NAMESPACE", "_GROUP", "_MARK", "_ID", "_BUILD", "_BUILT", "_HOSTING", "_PROFILE", "_CLUSTER", "_DOMAIN")
env = {}
if os.path.exists(".env"):
    env = dict(l.strip().split("=", 1) for l in open(".env") if "=" in l and not l.startswith("#"))
secret = {k: v.encode() for k, v in env.items() if len(v) > 7 and k != "SEED" and not k.endswith(OPEN)}
KEY = re.compile(rb"sk-[A-Za-z0-9_-]{20}|github_pat_\w{20}|gh[opsu]_\w{20}|AKIA[0-9A-Z]{16}|PRIVATE KEY-{5}|eyJ[\w-]{20,}\.eyJ[\w-]{20,}")
HOME = re.compile(rb"/Users/[a-z]+/|[\w.+-]+@(?:gmail|hotmail|outlook|icloud)\.com", re.I)
FORMER = re.compile(b"ws" + b"o2", re.I)      # written in two parts, so that this file passes its own check

def check(where, b):
    bad = [f"{where}: value of {k}" for k, v in secret.items() if v in b]
    bad += [f"{where}: looks like a key"] * bool(KEY.search(b)) + [f"{where}: personal path or address"] * bool(HOME.search(b))
    return bad + [f"{where}: former company name"] * bool(FORMER.search(b))

bad = []
if "--history" in sys.argv:
    for line in subprocess.check_output(["git", "rev-list", "--objects", "--all"], text=True).splitlines():
        oid, _, name = line.partition(" ")
        if name and subprocess.check_output(["git", "cat-file", "-t", oid], text=True).strip() == "blob":
            bad += check(f"history {name}@{oid[:7]}", subprocess.check_output(["git", "cat-file", "blob", oid]))
else:
    for f in subprocess.check_output(["git", "diff", "--cached", "--name-only", "--diff-filter=d", "-z"], text=True).split("\0")[:-1] + subprocess.check_output(["git", "ls-files", "-z"], text=True).split("\0")[:-1]:
        try: bad += check(f, subprocess.check_output(["git", "show", ":" + f], stderr=subprocess.DEVNULL))
        except subprocess.CalledProcessError: pass
        if os.path.basename(f).startswith(".env") and f != ".env.example": bad.append(f"{f}: must not be tracked")
print("\n".join(sorted(set(bad))) if bad else f"secret scan: clean ({len(secret)} values from .env checked)"); sys.exit(bool(bad))
