import SwiftUI

private enum CoverQuarter: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { context.height / 4 }
}

extension VerticalAlignment {
    static let coverQuarter = VerticalAlignment(CoverQuarter.self)
}
