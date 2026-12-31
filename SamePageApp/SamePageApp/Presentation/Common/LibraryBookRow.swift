import SwiftUI

struct LibraryBookRow: View {
    @StateObject private var cover = CoverViewModel()
    @State private var frame = CGRect.zero
    let item: LibraryItem
    let busy: Bool
    let hidden: Bool
    let open: (CoverOrigin?) -> Void

    var body: some View {
        Button {
            open(cover.image.map { CoverOrigin(id: item.id, frame: frame, image: $0) })
        } label: {
            HStack(spacing: 12) {
                BookCoverView(id: item.id, cover: item.cover, circle: true, model: cover)
                    .frame(width: 74, height: 74).clipShape(Circle())
                    .opacity(hidden ? 0 : 1)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title).font(.system(size: 17, weight: .bold)).tracking(-0.34)
                    if !item.author.isEmpty {
                        Text(item.author).font(.system(size: 14)).foregroundStyle(Theme.muted)
                    }
                    if let edition = item.editionLabel {
                        Text(edition).font(.footnote).foregroundStyle(Theme.muted)
                    }
                    if busy {
                        HStack {
                            ProgressView().controlSize(.small)
                            Text("Выполняется…").font(.footnote)
                        }
                    }
                }
                .lineLimit(1).multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                ReadingRing(progress: item.progress)
            }
            .padding(.trailing, 12)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 37))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("library-" + item.id.uuidString)
    }
}

#Preview("Без картинки") {
    LibraryBookRow(item: LibraryItem(id: UUID(), title: "Метель", author: "А. С. Пушкин",
        language: "ru", status: .reading, progress: 0.43, updatedAt: .now), busy: false, hidden: false) { _ in }
}
