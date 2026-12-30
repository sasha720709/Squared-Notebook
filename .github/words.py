"""Finds words of the app that have no translation. After a build: python3 .github/words.py <derived data>"""
import json, pathlib, sys

catalog = {}
for place in "ShareMenu", "SquaredNotebook": catalog |= json.load(open(place + "/Localizable.xcstrings"))["strings"]
languages = {"ru", "he", "ar", "de", "fr", "es", "it"}
missing, seen = {}, 0
for file in pathlib.Path(sys.argv[1]).rglob("*.stringsdata"):
    if "SquaredNotebook.build" not in str(file): continue
    text, at, reader = file.read_text(), 0, json.JSONDecoder()
    while text[at:].strip():
        at += len(text[at:]) - len(text[at:].lstrip())
        one, at = reader.raw_decode(text, at)
        for entry in one.get("tables", {}).get("Localizable", []):
            seen += 1
            known = catalog.get(entry["key"], {})
            if known.get("shouldTranslate", True) and languages - set(known.get("localizations", {})):
                missing[entry["key"]] = pathlib.Path(one["source"]).name
for key, source in sorted(missing.items(), key=lambda pair: pair[1]): print(f"{source}: {key!r}")
print(f"{len(missing)} of {seen} texts have no translation")
sys.exit(1 if missing or not seen else 0)
