import CoreText
import Foundation
let all = CTFontManagerCopyAvailablePostScriptNames() as! [String]
print(all.joined(separator: "\n"))
