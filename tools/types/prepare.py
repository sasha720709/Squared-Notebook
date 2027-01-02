"""Copies the sources for a look at their types without a Mac: all imports of Apple give way to one module of stand-ins."""
import pathlib, re, sys
source, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
for old in out.glob('*.swift'): old.unlink()
files = sorted(source.glob("*.swift")) + sorted((source / "Slides").glob("*.swift")) + (sorted((source.parent / "Handover").glob("*.swift")) if source.name == "SquaredNotebook" else [])
OWN = {'Foundation', 'Observation'}
for file in files:
    text = file.read_text()
    def given(found):
        return found.group(0) if found.group(1) in OWN else ''
    text = re.sub(r'^(?:@preconcurrency |@_exported )?import ([A-Za-z]+)(?:\.[A-Za-z]+)?[ \t]*$', given, text, flags=re.M)
    text = re.sub(r'#selector\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)', 'Selector("x")', text)
    text = re.sub(r'@objc(?:\([^)]*\))?[ \t]+', '', text)
    text = re.sub(r'@objc(?:\([^)]*\))?$', '', text, flags=re.M)
    text = re.sub(r'\b(SwiftUI|UIKit|PencilKit|PDFKit|WebKit|CoreGraphics|CoreText|AVFoundation|Speech|Vision)\.(?=[A-Z])', 'Apple.', text)
    # Both StoreKit and SwiftUI have a `Transaction`. Where both are imported, the name alone is only clear if something follows
    # that one of them doesn't have; as a type it stands for SwiftUI's here, and what comes from StoreKit doesn't fit then.
    if re.search(r'^import StoreKit$', file.read_text(), flags=re.M):
        looks = re.search(r'^import SwiftUI$', file.read_text(), flags=re.M)
        text = re.sub(r'\bStoreKit\.Transaction\b', 'Apple.StoreTransaction', text)
        text = re.sub(r'\bStoreKit\.(?=[A-Z])', 'Apple.', text)
        text = re.sub(r'(?<![\w.])Transaction(?=\.(?:updates|currentEntitlements|all|unfinished|latest)\b)' if looks else r'(?<![\w.])Transaction\b', 'StoreTransaction', text)
    text = text.replace('@NSManaged ', '')
    text = text.replace('.byWords', '.byLines')
    def entry(found):
        name, kind, value = found.group(1), found.group(2), (found.group(3) or '').strip()
        kind = (kind or '').strip() or ('Bool' if value in ('true', 'false') else 'Int' if re.fullmatch(r'-?\d+', value) else 'Double' if re.fullmatch(r'-?\d+\.\d+', value) else value.split('.')[0].split('(')[0])
        return f'var {name}: {kind} {{ get {{ {value or "nil"} }} set {{}} }}'
    text = re.sub(r'@Entry var (\w+)(?:: ([^=\n]+?))?(?: = ([^\n]+))?$', entry, text, flags=re.M)
    (out / file.name).write_text('@testable import Apple; import Foundation; import Observation; ' + text)
print(len(files), 'files')
