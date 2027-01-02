import Foundation

// Network and CoreMotion, only what the bump test uses.
public enum NWEndpoint: Hashable, Sendable { case service(name: String, type: String, domain: String, interface: NWInterface?), unix(path: String) }
public final class NWInterface: Hashable, @unchecked Sendable { public static func == (a: NWInterface, b: NWInterface) -> Bool { a === b }; public func hash(into hasher: inout Hasher) {} }
public class NWProtocolOptions {}
public class NWProtocolTCP { public class Options: NWProtocolOptions { public override init() {}; public var noDelay: Bool { get { fatalError() } set {} } } }
public class NWProtocolTLS { public class Options: NWProtocolOptions { public override init() {} } }
public final class NWParameters: @unchecked Sendable { public init(tls: NWProtocolTLS.Options?, tcp: NWProtocolTCP.Options = .init()) {}; public var includePeerToPeer: Bool { get { fatalError() } set {} } }
public enum NWError: Error { case posix(Int32), dns(Int32), tls(Int32) }
public final class NWConnection: @unchecked Sendable {
    public enum State { case setup, waiting(NWError), preparing, ready, failed(NWError), cancelled }
    public final class ContentContext: Sendable { public static let defaultMessage = ContentContext() }
    public enum SendCompletion { case contentProcessed(@Sendable (NWError?) -> Void), idempotent }
    public init(to: NWEndpoint, using: NWParameters) {}
    public var endpoint: NWEndpoint { fatalError() }
    public var stateUpdateHandler: (@Sendable (State) -> Void)? { get { fatalError() } set {} }
    public func start(queue: DispatchQueue) {}
    public func cancel() {}
    public func send(content: Data?, contentContext: ContentContext = .defaultMessage, isComplete: Bool = true, completion: SendCompletion) {}
    public func receive(minimumIncompleteLength: Int, maximumLength: Int, completion: @escaping @Sendable (Data?, ContentContext?, Bool, NWError?) -> Void) {}
}
public final class NWListener: @unchecked Sendable {
    public enum State { case setup, waiting(NWError), ready, failed(NWError), cancelled }
    public struct Service: Sendable { public init(name: String? = nil, type: String, domain: String? = nil, txtRecord: Data? = nil) {} }
    public init(using: NWParameters) throws {}
    public var service: Service? { get { fatalError() } set {} }
    public var stateUpdateHandler: (@Sendable (State) -> Void)? { get { fatalError() } set {} }
    public var newConnectionHandler: (@Sendable (NWConnection) -> Void)? { get { fatalError() } set {} }
    public func start(queue: DispatchQueue) {}
    public func cancel() {}
}
public final class NWBrowser: @unchecked Sendable {
    public enum State { case setup, ready, failed(NWError), cancelled, waiting(NWError) }
    public enum Descriptor: Sendable { case bonjour(type: String, domain: String?) }
    public struct Result: Hashable, Sendable { public enum Change: Hashable, Sendable { case identical }; public let endpoint: NWEndpoint }
    public init(for: Descriptor, using: NWParameters) {}
    public var browseResults: Set<Result> { fatalError() }
    public var stateUpdateHandler: (@Sendable (State) -> Void)? { get { fatalError() } set {} }
    public var browseResultsChangedHandler: (@Sendable (Set<Result>, Set<Result.Change>) -> Void)? { get { fatalError() } set {} }
    public func start(queue: DispatchQueue) {}
    public func cancel() {}
}
public struct CMAcceleration: Sendable { public var x: Double, y: Double, z: Double }
public class CMLogItem { public var timestamp: TimeInterval { fatalError() } }
public class CMAccelerometerData: CMLogItem { public var acceleration: CMAcceleration { fatalError() } }
public class CMMotionManager { public init() {}; public var accelerometerUpdateInterval: TimeInterval = 0; public var isAccelerometerAvailable: Bool { fatalError() }; public func startAccelerometerUpdates(to: OperationQueue, withHandler: @escaping (CMAccelerometerData?, Error?) -> Void) {}; public func stopAccelerometerUpdates() {} }
