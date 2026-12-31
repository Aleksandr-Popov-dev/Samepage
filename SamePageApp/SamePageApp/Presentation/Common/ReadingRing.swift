import SwiftUI

struct ReadingRing: View {
    let progress: Double?

    var body: some View {
        let complete = progress == 1
        ZStack {
            Circle().fill(Color(white: 9/255))
            Circle().stroke(Color.white.opacity(21/255), lineWidth: 3)
            if let progress {
                Circle().trim(from: 0, to: progress)
                    .stroke(complete ? Theme.success : Theme.accent, lineWidth: 3)
                    .rotationEffect(.degrees(-90))
                Text("\(Int((progress * 100).rounded()))%")
                    .foregroundStyle(complete ? Theme.success : Theme.text)
            } else {
                Text("—").foregroundStyle(Theme.muted)
            }
        }
        .font(.system(size: 12, weight: .semibold)).monospacedDigit()
        .frame(width: 47, height: 47).padding(1.5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Прогресс чтения")
        .accessibilityValue(progress.map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
    }
}

#Preview {
    HStack {
        ReadingRing(progress: nil)
        ReadingRing(progress: 0.42)
        ReadingRing(progress: 1)
    }.padding().background(Theme.panel)
}
