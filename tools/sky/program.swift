import Foundation
@testable import SquaredNotebook
setvbuf(stdout, nil, _IOLBF, 0)
Task { @MainActor in
    await Try().run()
    exit(wrong == 0 ? 0 : 1)
}
dispatchMain()
