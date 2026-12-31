import SwiftUI

enum Theme {
    static let accent = Color(red: 1, green: 129/255, blue: 46/255)
    static let peach = Color(red: 1, green: 164/255, blue: 96/255)
    static let text = Color(red: 250/255, green: 248/255, blue: 246/255)
    static let paper = Color(red: 230/255, green: 225/255, blue: 217/255)
    static let muted = Color(red: 167/255, green: 165/255, blue: 164/255)
    static let panel = Color(red: 24/255, green: 24/255, blue: 25/255)
    static let sheet = Color(red: 27/255, green: 27/255, blue: 29/255)
    static let error = Color(red: 1, green: 128/255, blue: 118/255)
    static let success = Color(red: 129/255, green: 216/255, blue: 174/255)
    static let section = Font.system(size: 23, weight: .bold)
    static let panelClearance: CGFloat = 109
}

extension View {
    func sheetSurface() -> some View {
        self.background(Theme.sheet.ignoresSafeArea())
            .presentationBackground(Theme.sheet)
            .presentationDetents([.fraction(0.83)])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(32)
            .foregroundStyle(Theme.text)
            .tint(Theme.accent)
    }

    func roundIcon() -> some View {
        self.labelStyle(.iconOnly)
            .font(.system(size: 21, weight: .medium))
            .foregroundStyle(Theme.text)
            .frame(width: 40, height: 40)
            .background(.white.opacity(0.08), in: Circle())
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}
