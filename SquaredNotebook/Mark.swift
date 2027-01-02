import SwiftUI

/// The app's own sign, the page with eyes, where an AI does a job, in the colour of the other buttons. It is the same
/// for every AI: their own signs need the permission of their companies.
struct Mark: View {
    let size: Double
    @Doer private var job: Job

    init(_ job: Job, size: Double = 26) {
        self.size = size
        _job = Doer(job)
    }

    var body: some View {
        Group {
            // Without an AI, one that belongs to nobody.
            if job.ready { Image("Own").resizable().scaledToFit() } else { Image(systemName: "sparkles").resizable().scaledToFit().padding(size * 0.08) }
        }
        .frame(width: size, height: size)
    }
}
