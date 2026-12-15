#!/usr/bin/env python3
"""Show LM Studio download progress (lms get prints none when run in the background).
Usage: download-progress.py [model-filter]   e.g. download-progress.py qwen4"""
import json, os, sys
flt = (sys.argv[1] if len(sys.argv) > 1 else "").lower()
d = json.load(open(os.path.expanduser("~/.lmstudio/.internal/download-jobs-info.json")))
jobs = [j for j in d["jobs"] if j["jobIdentifier"].startswith("resolvedArtifactDownload") and flt in j["jobIdentifier"].lower()]
for j in jobs[-3:]:
    done = tot = sp = 0
    for t in j["tasks"]:
        dl = t.get("download") or {}
        done += dl.get("downloadedSizeBytes") or 0
        tot += dl.get("totalSizeBytes") or 0
        sp += dl.get("speedBytesPerSecond") or 0
    name = j["jobIdentifier"].split(":")[1:3]
    eta = f", ETA ~{(tot - done) / sp / 60:.0f} min" if sp else ""
    print(f'{"/".join(name)}  {j["jobState"]["type"]}: {done/1e9:.1f} / {tot/1e9:.1f} GB '
          f'({100*done/max(tot,1):.0f}%), {sp/1e6:.1f} MB/s{eta}')
