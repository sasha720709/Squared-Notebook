import UIKit

extension UndoManager {
    /// At the end of each of its events the system closes the step. In this program none ever comes, so all that was done since
    /// the beginning would be one step. This is what the system would call. Whether it is closed now.
    @discardableResult
    func ends() -> Bool {
        let close = NSSelectorFromString("_endTopLevelGroupings")
        guard groupingLevel > 0, !isUndoing, !isRedoing else { return groupingLevel == 0 }
        guard responds(to: close) else { return false }
        perform(close)
        return groupingLevel == 0
    }
}

extension Try {
    /// An event of the system ends, and with it each step in all notebooks that are open.
    func eventEnds() {
        for desk in Desk.opened {
            for page in desk.notebook.flatMap({ store[$0] })?.pages ?? [] { desk.strip.view(page)?.canvas.undo.ends() }
        }
    }
}
