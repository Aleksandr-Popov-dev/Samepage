#if DEBUG
import SwiftUI
import Testing
@testable import SamePageApp

@MainActor
struct AuthPreviewTests {
    @Test
    func rendersAllPreviewStates() throws {
        for preview in AuthPreview.allCases where preview != .signedIn {
            let view = AuthSessionView(viewModel: preview.makeViewModel())
                .frame(width: 402, height: 874)
            let renderer = ImageRenderer(content: view)
            let image = try #require(renderer.cgImage)
            #expect(image.width == 402)
            #expect(image.height == 874)
        }
    }
}
#endif
