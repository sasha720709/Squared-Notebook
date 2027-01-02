"""Names of Apple's frameworks that a file uses without the line `import`. The type check without a Mac can't see that.
Usage: imports.py <file.swift> ..."""
import re, sys
KNOWN = [(r"PK[A-Z]\w+", "PencilKit"), (r"PDF(?:Document|View|Page|Annotation|Selection|Action\w*|Destination|Display\w*|Border|Outline|Thumbnail\w*)\b", "PDFKit"),
         (r"WK[A-Z]\w+", "WebKit"), (r"AV(?:Audio|Speech|Asset|Capture|Player)\w*", "AVFoundation"), (r"VNDocument\w+", "VisionKit"), (r"VN(?:Recognize|Image|Request)\w+", "Vision"),
         (r"SF(?:Speech|Transcription)\w+", "Speech"), (r"ASWeb\w+|ASAuthorization\w+", "AuthenticationServices"), (r"PHPicker\w+|PhotosPicker\w*", "PhotosUI"),
         (r"UTType\b", "UniformTypeIdentifiers"), (r"OSAllocatedUnfairLock\b", "os"), (r"MTL[A-Z]\w+", "Metal"), (r"CI(?:Image|Filter|Context)\b", "CoreImage"),
         (r"UI[A-Z]\w+", "UIKit"), (r"(?:UIHostingController|NavigationStack|VStack|HStack|ZStack|EnvironmentValues)\b", "SwiftUI"), (r"UNUser\w+", "UserNotifications"),
         (r"Insecure|SHA256|SymmetricKey", "CryptoKit"), (r"CK[A-Z]\w+", "CloudKit")]
GIVES = {"SwiftUI": {"UIKit", "UniformTypeIdentifiers"}, "PencilKit": {"UIKit"}, "PDFKit": {"UIKit"}, "WebKit": {"UIKit"}, "PhotosUI": {"SwiftUI", "UIKit", "UniformTypeIdentifiers"}, "Speech": {"AVFoundation"}, "VisionKit": {"UIKit"}, "AVKit": {"AVFoundation"}}
bad = 0
for name in sys.argv[1:]:
    s = open(name).read()
    has = set(re.findall(r"^\s*(?:@\w+ )?import (?:struct |class |enum |func )?(\w+)", s, re.M))
    for one in list(has): has |= GIVES.get(one, set())
    code = re.sub(r"//[^\n]*", "", s)
    code = re.sub(r'"(?:\\.|[^"\\\n])*"', '""', code)
    for pattern, module in KNOWN:
        found = re.search(r"(?<![\w.])(?:" + pattern + ")", code)
        if found and module not in has:
            bad += 1
            print(f"{name}: {found.group(0)} needs import {module} (line {code[:found.start()].count(chr(10)) + 1})")
print(f"{bad} missing imports in {len(sys.argv) - 1} files")
