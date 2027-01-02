import Foundation

// UIKit, only what the page for Apple's tap between two iPhones uses.
class UIActivityItemsConfiguration: NSObject { init(itemProviders: [NSItemProvider]) {} }
extension UIResponder { var activityItemsConfiguration: UIActivityItemsConfiguration? { get { no() } set {} } }
extension UIView { var centerYAnchor: NSLayoutAnchor<Double> { fatalError() } }
class UIStackView: UIView { convenience init(arrangedSubviews: [UIView]) { no() }; var axis: NSLayoutConstraint.Axis { get { no() } set {} }; var spacing: CGFloat { get { no() } set {} } }
