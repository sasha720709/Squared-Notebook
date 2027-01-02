import Foundation

/// A short, hard push, as when two devices are knocked together.
struct Knock: Equatable {
    /// When it began, in seconds by this device's own clock.
    var time: Double
    /// The largest change between two readings, in g.
    var strength: Double
}

/// Finds knocks in what the motion sensor says a hundred times a second. Turning, walking and putting down change slowly,
/// a knock jumps from one reading to the next.
struct Feeler {
    /// Nothing weaker is a knock. An iPad that lies on a table hardly moves. Estimated, to be set right with real devices.
    static let least = 0.05
    /// How many times stronger than the usual shaking it has to be.
    static let times = 6.0
    /// How long one is listened to, and until when it still trembles.
    static let length = 0.05, rest = 0.3

    private var last: (x: Double, y: Double, z: Double)?
    private var usual = 0.01
    private var now: Knock?
    private var deaf = -Double.infinity
    /// What it still trembles from. Something harder is a knock of its own: a hand that only touched the iPad mustn't hide it.
    private var before = 0.0
    /// The largest change since it was last asked for, and what it would have taken, for the list of the test.
    private(set) var most = 0.0
    var limit: Double { max(Self.least, usual * Self.times) }
    mutating func forget() { most = 0 }

    /// For a while nothing counts, because the device is about to tremble by itself.
    mutating func rest(until time: Double) { (now, deaf, before) = (nil, time, .infinity) }

    /// Gives a knock once it is over.
    mutating func feel(_ x: Double, _ y: Double, _ z: Double, at time: Double) -> Knock? {
        defer { last = (x, y, z) }
        guard let last else { return nil }
        let jump = ((x - last.x) * (x - last.x) + (y - last.y) * (y - last.y) + (z - last.z) * (z - last.z)).squareRoot()
        most = max(most, jump)
        if var knock = now {
            // It began with a mere touch: the knock is where it got hard.
            if jump > knock.strength * 3 { knock.time = time }
            knock.strength = max(knock.strength, jump)
            now = knock
            guard time - knock.time >= Self.length else { return nil }
            (now, deaf, before) = (nil, knock.time + Self.rest, knock.strength)
            return knock
        }
        if jump > limit, time >= deaf || jump > before * 1.5 { now = Knock(time: time, strength: jump) } else { usual += (min(jump, 0.5) - usual) * 0.02 }
        return nil
    }
}

/// How far the clock of another device is from this one. The quickest answer says it best.
struct Offset {
    private var answers: [(way: Double, off: Double)] = []

    /// Asked and heard by this clock, answered by the other one.
    mutating func heard(asked: Double, answered: Double, heard: Double) {
        answers.append((heard - asked, answered - (asked + heard) / 2))
        if answers.count > 20 { answers.removeFirst() }
    }
    private var best: (way: Double, off: Double)? { answers.min { $0.way < $1.way } }
    /// At most so far wrong, in seconds.
    var doubt: Double? { best.map { $0.way / 2 } }
    func here(_ there: Double) -> Double? { best.map { there - $0.off } }
}

/// Which device was knocked together with this one. In doubt none: a note must never go to somebody else.
struct Partner {
    enum Found: Equatable { case nobody, several, one(String, apart: Double) }
    /// Two readings and a little more. What the clocks may be wrong comes on top.
    static let near = 0.04
    /// One of the two was pushed at least so hard. Two that only trembled a little don't belong together. Sasha's knocks were 1.3 to 2.5 g on the iPhone, picking it up 0.2 to 0.7.
    static let hard = 0.8
    /// So long the others have time to tell of theirs.
    static let patience = 0.35
    /// And so long it may still come: the radio of an iPhone sleeps now and then.
    static let late = 1.5

    private var heard: [(from: String, knock: Knock, doubt: Double)] = []

    /// The time is already by the clock of this device.
    mutating func hear(from: String, _ knock: Knock, doubt: Double) {
        heard.append((from, knock, doubt))
        heard.removeAll { $0.knock.time < knock.time - 10 }
    }
    /// The knock of another device that comes closest to this one, to see afterwards why it didn't count.
    func nearest(_ knock: Knock) -> (from: String, apart: Double, strength: Double)? {
        heard.min { abs($0.knock.time - knock.time) < abs($1.knock.time - knock.time) }.map { ($0.from, abs($0.knock.time - knock.time), $0.knock.strength) }
    }
    func find(_ knock: Knock) -> Found {
        var all: [String: Double] = [:]
        for one in heard where abs(one.knock.time - knock.time) <= Self.near + min(one.doubt, 0.03) && max(one.knock.strength, knock.strength) >= Self.hard {
            all[one.from] = min(all[one.from] ?? .infinity, abs(one.knock.time - knock.time))
        }
        guard let first = all.first else { return .nobody }
        return all.count > 1 ? .several : .one(first.key, apart: first.value)
    }
}
