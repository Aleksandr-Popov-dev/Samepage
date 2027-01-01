import SwiftUI
import UniformTypeIdentifiers

struct BookView: View {
    @ObservedObject var viewModel: BookViewModel
    var isActive = true
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @State private var finger: SpatialEventCollection.Event.ID?
    @State private var interrupted = false
    @State private var appeared = true
    @State private var presentedBookID: UUID?
    @State private var showsImporter = false

    var body: some View {
        GeometryReader { geometry in
            content(height: geometry.size.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .task(id: geometry.size) {
                    await viewModel.paginate(for: geometry.size)
                }
        }
        .overlay(alignment: .top) {
            if isActive, case .reading = viewModel.state, viewModel.isPanelVisible {
                ReaderControls(model: viewModel)
                    .transition(.asymmetric(insertion: .opacity, removal: .identity))
            }
        }
        .background(viewModel.readingSettings.paperColor.ignoresSafeArea())
        .overlay {
            Color.black.opacity(1 - viewModel.readingSettings.intensity)
                .ignoresSafeArea().allowsHitTesting(false)
        }
        .sheet(isPresented: Binding(
            get: { viewModel.selection != nil && viewModel.definition != nil },
            set: { visible in
                if !visible { Task { @MainActor in viewModel.dismissDefinition() } }
            }
        )) {
            if let term = viewModel.definition { SystemDictionaryView(term: term) }
        }
        .alert("Определение не найдено", isPresented: Binding(
            get: { viewModel.selection != nil && viewModel.definition == nil },
            set: { visible in
                if !visible { Task { @MainActor in viewModel.dismissDefinition() } }
            }
        )) {
            Button("Закрыть", role: .cancel) {}
        }
        .fileImporter(isPresented: $showsImporter, allowedContentTypes: [.epub]) { result in
            Task { await viewModel.handleSelection(result) }
        }
    }

    // MARK: - States

    @ViewBuilder
    private func content(height: CGFloat) -> some View {
        switch viewModel.state {
        case .empty:
            picker(height: height)
        case .loading:
            ProgressView("Загрузка книги…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    if viewModel.isDownloading {
                        Text("Загружаем книгу с сервера…").font(.footnote).foregroundStyle(Theme.muted)
                            .padding(.bottom, Theme.panelClearance)
                    }
                }
        case .error(let message, let canReturn):
            picker(height: height, message: message, canReturn: canReturn)
        case .reading(let page, let counter):
            let layout = ReaderLayout(size: page.style.size, compact: viewModel.isPanelVisible)
            BookPageView(page: page, settings: viewModel.settings, selection: viewModel.selection)
                .overlay(alignment: .bottom) {
                    Text(verbatim: counter)
                        .font(.system(size: 14))
                        .monospacedDigit().foregroundStyle(viewModel.settings.counterColor)
                        .frame(height: page.style.footerHeight)
                        .padding(.bottom, page.style.bottomInset)
                }
                .scaleEffect(layout.scale, anchor: .top)
                .frame(width: layout.size.width * layout.scale, height: layout.size.height * layout.scale, alignment: .top)
                .contentShape(Rectangle())
                .gesture(SpatialEventGesture()
                    .onChanged(process)
                    .onEnded { events in
                        if events.first?.phase == .ended { process(events) }
                        if finger != nil { viewModel.cancelTouch() }
                        resetTouch()
                    })
                .onChange(of: isActive) { _, active in
                    if !active { interruptTouch(); resetTouch() }
                }
                .onChange(of: phase) { _, _ in interruptTouch() }
                .onDisappear { interruptTouch(); resetTouch() }
                .padding(.top, layout.top)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .opacity(appeared || reduced ? 1 : 0)
                .offset(y: appeared || reduced ? 0 : 22)
                .scaleEffect(appeared || reduced ? 1 : 0.96)
                .task(id: viewModel.book?.id) {
                    guard let id = viewModel.book?.id, presentedBookID != id else {
                        appeared = true
                        return
                    }
                    presentedBookID = id
                    guard !reduced else { appeared = true; return }
                    appeared = false
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    withAnimation(.timingCurve(0.2, 0.72, 0.24, 1, duration: 0.37).delay(0.045)) {
                        appeared = true
                    }
                }
                .animation(reduced ? nil : .timingCurve(0.22, 0.72, 0.24, 1, duration: 0.31), value: layout.compact)
        }
    }

    private func process(_ events: SpatialEventCollection) {
        guard events.isEmpty == false else { return }
        guard phase == .active, events.count == 1, let event = events.first,
              interrupted == false, finger == nil || finger == event.id else {
            interruptTouch()
            return
        }
        switch event.phase {
        case .active:
            if finger == nil {
                finger = event.id
                viewModel.beginTouch(event.location, time: event.timestamp)
            } else {
                viewModel.moveTouch(event.location)
            }
        case .ended:
            if finger != nil { viewModel.endTouch(event.location, time: event.timestamp) }
            finger = nil
        default:
            interruptTouch()
        }
    }

    private func interruptTouch() {
        interrupted = finger != nil || interrupted
        viewModel.cancelTouch()
    }

    private func resetTouch() {
        finger = nil
        interrupted = false
    }

    private func picker(height: CGFloat, message: String? = nil, canReturn: Bool = false) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                Image("v2Book").resizable().frame(width: 68, height: 68)
                    .foregroundStyle(Theme.accent).accessibilityHidden(true)
                    .padding(.bottom, 22)
                Text("Откройте книгу").font(.system(size: 30, weight: .bold)).tracking(-0.88)
                Text("Выберите книгу в приложении „Файлы“, чтобы начать чтение.")
                    .font(.system(size: 16)).lineSpacing(3).foregroundStyle(Color(red: 176/255, green: 174/255, blue: 173/255))
                    .frame(maxWidth: 306).padding(.top, 12)
                if let message {
                    Text(message)
                        .foregroundStyle(Theme.error)
                        .font(.subheadline)
                        .padding(.top, 18)
                        .onAppear { AccessibilityNotification.Announcement(message).post() }
                }
                chooseButton(message == nil ? "Выбрать книгу" : "Выбрать другой файл").padding(.top, 29)
                if canReturn {
                    Button("Вернуться к книге", action: viewModel.returnToBook)
                        .frame(minHeight: 44).padding(.top, 12)
                }
                if message == nil && viewModel.downloadFailed {
                    StatusMessage(text: "Не удалось загрузить книгу с сервера").padding(.top, 16)
                }
            }
            .frame(maxWidth: .infinity, minHeight: max(0, height - Theme.panelClearance))
            .multilineTextAlignment(.center).padding(.horizontal, 26)
            .padding(.bottom, Theme.panelClearance)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func chooseButton(_ title: String) -> some View {
        Button { showsImporter = true } label: {
            Label { Text(title) } icon: { Image("v2Folder").resizable().frame(width: 21, height: 21) }
                .frame(minWidth: 174, minHeight: 38).padding(.horizontal, 9)
        }
        .buttonStyle(ActionButtonStyle(wide: false))
        .shadow(color: Theme.accent.opacity(0.1), radius: 16, y: 6)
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
