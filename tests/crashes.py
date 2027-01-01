"""Prints why the app crashed and the code it was running, from the crash reports in a folder."""
import json
import pathlib
import sys

for path in sorted(pathlib.Path(sys.argv[1]).glob("*.ips")):
    if not path.name.startswith(("Deadspan", "com.apple.WebKit")):
        continue
    print("=====", path.name)
    try:
        report = json.loads(path.read_text().split("\n", 1)[1])
    except (ValueError, IndexError) as error:
        print("unreadable:", error)
        continue
    for key in ("procName", "captureTime", "procLaunch", "exception", "termination", "asi", "lastExceptionBacktrace"):
        if key in report:
            print(key, json.dumps(report[key])[:1500])
    images = report.get("usedImages", [])
    for thread in report.get("threads", []):
        if not (thread.get("triggered") or thread.get("queue") == "com.apple.main-thread"):
            continue
        print("thread", thread.get("id"), thread.get("name", ""), thread.get("queue", ""), "TRIGGERED" if thread.get("triggered") else "")
        for frame in thread.get("frames", [])[:45]:
            image = images[frame["imageIndex"]].get("name", "?") if frame.get("imageIndex", -1) < len(images) else "?"
            where = f" {frame['sourceFile']}:{frame.get('sourceLine')}" if "sourceFile" in frame else ""
            print(f"  {image}  {frame.get('symbol', hex(frame.get('imageOffset', 0)))}{where}")
