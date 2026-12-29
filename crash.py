import json, sys
text = open(sys.argv[1]).read().split("\n", 1)
report = json.loads(text[1])
print("Z C", report.get("exception"), report.get("termination", {}).get("reasons"), report.get("asi"))
images = report["usedImages"]
for thread in report["threads"]:
    if thread.get("triggered"):
        for frame in thread["frames"][:28]: print("Z C", images[frame["imageIndex"]].get("name"), frame.get("symbol", hex(frame["imageOffset"])), frame.get("sourceFile", ""), frame.get("sourceLine", ""))
