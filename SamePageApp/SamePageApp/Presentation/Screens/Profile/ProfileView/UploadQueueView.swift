import SwiftUI

struct UploadQueueView: View {
    let summary: UploadSummary
    let running: Bool
    let files: [URL]
    let states: [UploadFileState]

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 12) {
            if running {
                Text("Обработано \(summary.processed) из \(summary.found)")
                ProgressView(value: Double(summary.processed), total: Double(max(summary.found, 1)))
            } else {
                Text("Итог").font(.headline)
                LabeledContent("Найдено", value: String(summary.found))
                LabeledContent("Добавлено", value: String(summary.added))
                LabeledContent("Уже было", value: String(summary.duplicates))
                LabeledContent("С ошибкой", value: String(summary.failed))
                LabeledContent("Не обработано", value: String(summary.remaining))
            }
            ForEach(files.indices, id: \.self) { index in
                if case .failed(let reason) = states[index] {
                    Text(files[index].lastPathComponent)
                    Text("Ошибка — \(reason)").font(.footnote).foregroundStyle(Theme.error)
                } else if running {
                    Text(files[index].lastPathComponent)
                    status(states[index]).font(.footnote).foregroundStyle(Theme.muted)
                }
            }
        }
        .font(.subheadline).monospacedDigit()
        .padding(16).background(Theme.panel, in: RoundedRectangle(cornerRadius: 21))
    }

    private func status(_ state: UploadFileState) -> Text {
        switch state {
        case .waiting: Text("Ожидает")
        case .unpacking: Text("Распаковывается")
        case .uploading: Text("Отправляется")
        case .added: Text("Добавлена").foregroundColor(Theme.success)
        case .duplicate: Text("Уже в библиотеке").foregroundColor(Theme.success)
        case .failed: Text("Ошибка")
        }
    }
}

#Preview("Очередь") {
    UploadQueueView(
        summary: UploadSummary(found: 2), running: true,
        files: [URL(filePath: "1.epub"), URL(filePath: "2.epub")], states: [.uploading, .unpacking]
    )
}

#Preview("Итог") {
    UploadQueueView(
        summary: UploadSummary(found: 1, failed: 1), running: false,
        files: [URL(filePath: "1.epub")], states: [.failed("нет доступа к файлу")]
    )
}
