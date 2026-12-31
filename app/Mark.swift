import SwiftUI

/// The sign of the AI that does a job, in the colour of the other buttons: the bot that the user gave for Claude,
/// Gemini's star, or Qwen's own. It changes with the settings.
/// The App Store's version has the page with eyes instead, the app's own.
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
            if job.ready { Image(job.sign).resizable().scaledToFit() } else { Image(systemName: "sparkles").resizable().scaledToFit().padding(size * 0.08) }
        }
        .frame(width: size, height: size)
    }
}
