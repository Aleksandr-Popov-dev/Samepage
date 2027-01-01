import SwiftUI

struct UploadQueueView: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var lifted = false
    let summary: UploadSummary?
    let files: [URL]
    let states: [UploadFileState]

    var body: some View {
        let fraction = Double(summary?.processed ?? 0) / Double(max(1, summary?.found ?? 0))
        VStack(spacing: 14) {
            Image("v2Upload").resizable().frame(width: 30, height: 30)
                .foregroundStyle(Theme.accent).offset(y: lifted && !reduced ? -7 : 0)
                .animation(reduced ? nil : .easeInOut(duration: 0.7).repeatForever(), value: lifted)
                .onAppear { lifted = true }.accessibilityHidden(true)
            Text("Выгружаем книги…").font(.headline)
            GeometryReader { area in
                Capsule().fill(.white.opacity(0.15)).overlay(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: [Theme.accent, Color(red: 1, green: 0.75, blue: 0.57)],
                                                  startPoint: .leading, endPoint: .trailing))
                        .frame(width: area.size.width * fraction)
                        .animation(reduced ? nil : .easeOut(duration: 0.25), value: fraction)
                }
            }
            .frame(height: 5)
            .accessibilityElement().accessibilityLabel("Прогресс выгрузки")
            .accessibilityValue(fraction.formatted(.percent))
            if let index = states.firstIndex(where: { $0 == .uploading || $0 == .unpacking }),
               files.indices.contains(index) {
                Text(files[index].lastPathComponent).foregroundStyle(Theme.muted)
            }
        }
    }
}

#Preview("Выгрузка") {
    UploadQueueView(summary: UploadSummary(found: 2, added: 1),
                    files: [URL(filePath: "Книга.epub")], states: [.uploading])
}
#Preview("Поиск") { UploadQueueView(summary: nil, files: [], states: []) }
