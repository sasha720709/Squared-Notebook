// The model on the device and the handwriting reader: other people's libraries, as far as the app uses them.
enum MLXLMCommon {
    protocol Tokenizer { func encode(text: String, addSpecialTokens: Bool) -> [Int]; func decode(tokenIds: [Int], skipSpecialTokens: Bool) -> String; func convertTokenToId(_ token: String) -> Int?; func convertIdToToken(_ id: Int) -> String?; var bosToken: String? { get }; var eosToken: String? { get }; var unknownToken: String? { get }; func applyChatTemplate(messages: [[String: any Sendable]], tools: [[String: any Sendable]]?, additionalContext: [String: any Sendable]?) throws -> [Int] }
    enum Chat { struct Message { var images: [UserInput.Image] = []; static func system(_ t: String, images: [UserInput.Image] = []) -> Self { no() }; static func user(_ t: String, images: [UserInput.Image] = []) -> Self { no() }; static func assistant(_ t: String, images: [UserInput.Image] = []) -> Self { no() } } }
}
enum Tokenizers { protocol Tokenizer { func encode(text: String, addSpecialTokens: Bool) -> [Int]; func decode(tokens: [Int], skipSpecialTokens: Bool) -> String; func convertTokenToId(_ token: String) -> Int?; func convertIdToToken(_ id: Int) -> String?; var bosToken: String? { get }; var eosToken: String? { get }; var unknownToken: String? { get }; func applyChatTemplate(messages: [[String: any Sendable]], tools: [[String: any Sendable]]?, additionalContext: [String: any Sendable]?) throws -> [Int] } }
enum AutoTokenizer { static func from(modelFolder: URL) async throws -> any Tokenizers.Tokenizer { no() } }
protocol TokenizerLoader: Sendable { func load(from directory: URL) async throws -> any MLXLMCommon.Tokenizer }
final class ModelContainer: Sendable {}
enum Memory { static func clearCache() {}; nonisolated(unsafe) static var cacheLimit = 0; static var activeMemory: Int { 0 } }
final class VLMModelFactory: Sendable { static let shared = VLMModelFactory(); func loadContainer(from: URL, using: any TokenizerLoader) async throws -> ModelContainer { no() } }
struct UserInput { enum Image { case ciImage(CIImage), url(URL) }; struct Processing { init(maxPixels: Int) {} } }
struct GenerateParameters { init(maxTokens: Int? = nil, temperature: Float = 0, topP: Float = 1, repetitionPenalty: Float? = nil, repetitionContextSize: Int = 20) {} }
final class ChatSession: @unchecked Sendable { init(_ m: ModelContainer, generateParameters: GenerateParameters, processing: UserInput.Processing, additionalContext: [String: any Sendable]? = nil) {}; func streamResponse(to: [MLXLMCommon.Chat.Message]) -> AsyncThrowingStream<String, any Error> { no() }; func synchronize() async {} }
enum MLKitDigitalInkRecognition {
    class StrokePoint: NSObject { init(x: Float, y: Float, t: Int) {}; init(x: Float, y: Float) {} }
    class Stroke: NSObject { init(points: [StrokePoint]) {} }
    class Ink: NSObject { init(strokes: [Stroke]) {} }
}
typealias StrokePoint = MLKitDigitalInkRecognition.StrokePoint
class DigitalInkRecognitionModelIdentifier: NSObject { init?(forLanguageTag: String) {} }
class DigitalInkRecognitionModel: NSObject { init(modelIdentifier: DigitalInkRecognitionModelIdentifier) {} }
class DigitalInkRecognizerOptions: NSObject { init(model: DigitalInkRecognitionModel) {} }
class DigitalInkRecognitionCandidate: NSObject { var text: String { "" } }
class DigitalInkRecognitionResult: NSObject { var candidates: [DigitalInkRecognitionCandidate] { [] } }
class DigitalInkRecognizer: NSObject { static func digitalInkRecognizer(options: DigitalInkRecognizerOptions) -> DigitalInkRecognizer { no() }; func recognize(ink: MLKitDigitalInkRecognition.Ink, completion: @escaping (DigitalInkRecognitionResult?, (any Error)?) -> Void) {} }
class ModelDownloadConditions: NSObject { init(allowsCellularAccess: Bool, allowsBackgroundDownloading: Bool) {} }
class ModelManager: NSObject { static func modelManager() -> ModelManager { no() }; func isModelDownloaded(_ m: DigitalInkRecognitionModel) -> Bool { false }; @discardableResult func download(_ m: DigitalInkRecognitionModel, conditions: ModelDownloadConditions) -> Progress { no() }; func deleteDownloadedModel(_ m: DigitalInkRecognitionModel, completion: @escaping ((any Error)?) -> Void) {} }
extension Notification.Name { static let mlkitModelDownloadDidSucceed = Self(""), mlkitModelDownloadDidFail = Self("") }
