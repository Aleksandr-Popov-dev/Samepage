import Foundation

nonisolated struct PageLine: Equatable, Sendable {
    let text: String
    let kind: PageTextKind
    let baseline: CGPoint
}
