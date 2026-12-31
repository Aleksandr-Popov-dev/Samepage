import SwiftUI

struct CoverOrigin {
    let id: UUID
    let frame: CGRect
    let image: CGImage
}

extension EnvironmentValues {
    @Entry var coverOrigin: CoverOrigin?
}
