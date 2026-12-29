import SwiftUI
import UniformTypeIdentifiers

struct BookView: View {
    @ObservedObject var viewModel: BookViewModel
    @State private var showsImporter = false

    var body: some View {
        GeometryReader { geometry in
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .task(id: geometry.size) {
                    await viewModel.paginate(for: geometry.size)
                }
        }
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .fileImporter(isPresented: $showsImporter, allowedContentTypes: [.epub]) { result in
            Task { await viewModel.handleSelection(result) }
        }
    }

    // MARK: - States

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .empty:
            VStack(spacing: 16) {
                Image(systemName: "book.fill")
                    .font(.system(size: 60))
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text("Откройте книгу")
                    .font(.title.bold())
                Text("Выберите файл в формате EPUB в приложении „Файлы“, чтобы начать чтение.")
                    .foregroundStyle(.secondary)
                if viewModel.downloadFailed {
                    Text("Не удалось загрузить книгу с сервера")
                        .foregroundStyle(.red)
                }
                chooseButton("Выбрать книгу")
            }
            .multilineTextAlignment(.center)
            .padding(24)
        case .loading:
            ProgressView("Загрузка книги…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    if viewModel.isDownloading {
                        Text("Загружаем книгу с сервера…").padding(.bottom, 76)
                    }
                }
        case .error(let message, let canReturn):
            VStack(spacing: 16) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.largeTitle)
                    .foregroundStyle(.orange)
                Text(message)
                chooseButton("Выбрать другую книгу")
                if canReturn {
                    Button("Вернуться к книге", action: viewModel.returnToBook)
                }
            }
            .multilineTextAlignment(.center)
            .padding(24)
        case .reading(let page, let counter):
            BookPageView(page: page)
                .overlay(alignment: .bottom) {
                    Text(verbatim: counter)
                        .font(.system(size: 14))
                        .foregroundStyle(.white)
                        .frame(height: page.style.footerHeight)
                }
                .contentShape(Rectangle())
                .onTapGesture { location in
                    viewModel.tapPage(at: location.x)
                }
        }
    }

    private func chooseButton(_ title: String) -> some View {
        Button(title, systemImage: "folder") { showsImporter = true }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(.orange)
            .foregroundStyle(.black)
    }
}

#if DEBUG
#Preview("Выбор книги") {
    BookView(viewModel: BookPreview.empty.makeViewModel())
}

#Preview("Загрузка") {
    BookView(viewModel: BookPreview.loading.makeViewModel())
}

#Preview("Загрузка с сервера") {
    BookView(viewModel: BookPreview.downloading.makeViewModel())
}

#Preview("Ошибка загрузки") {
    BookView(viewModel: BookPreview.downloadError.makeViewModel())
}

#Preview("Ошибка файла") {
    BookView(viewModel: BookPreview.error.makeViewModel())
}

#Preview("Ошибка с возвратом") {
    BookView(viewModel: BookPreview.returnToBook.makeViewModel())
}

#Preview("Чтение") {
    BookView(viewModel: BookPreview.reading.makeViewModel())
}
#endif
