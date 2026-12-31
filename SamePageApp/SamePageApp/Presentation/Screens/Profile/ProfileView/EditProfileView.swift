import PhotosUI
import SwiftUI

struct EditProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: EditProfileViewModel
    @State private var item: PhotosPickerItem?

    init(user: UserMe, save: SaveProfileUseCase) {
        _model = StateObject(wrappedValue: EditProfileViewModel(user: user, save: save))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                SheetHeader(title: "Редактировать профиль") { dismiss() }
                if let image = model.preview {
                    Image(decorative: image, scale: 1)
                        .resizable().scaledToFill().frame(width: 74, height: 74).clipShape(Circle())
                } else {
                    AvatarView(url: model.user.avatarURL, initials: model.user.initials, size: 74)
                }
                PhotosPicker(selection: $item, matching: .images, preferredItemEncoding: .current) {
                    Label { Text("Изменить фото") } icon: { Image("v2Camera").resizable().frame(width: 21, height: 21) }
                }
                .foregroundStyle(Theme.accent)
                .accessibilityLabel("Сменить аватар")
                TextField("Полное имя", text: Binding(get: { model.name }, set: model.setName))
                    .textContentType(.name)
                    .keyboardType(.asciiCapable)
                    .textFieldStyle(InputFieldStyle(icon: "v2User", fill: .white.opacity(0.05)))
                if let error = model.error {
                    StatusMessage(text: error)
                }
                Button {
                    Task { if await model.save() { dismiss() } }
                } label: {
                    Text(model.busy ? "Загрузка…" : "Сохранить").frame(maxWidth: .infinity)
                }
                .buttonStyle(ActionButtonStyle(wide: true))
            }
            .padding(22)
        }
        .sheetSurface()
        .presentationDetents([.fraction(0.83)])
        .disabled(model.busy)
        .interactiveDismissDisabled(model.busy)
        .task(id: item) {
            guard let item else { return }
            await model.choosePhoto { try await item.loadTransferable(type: Data.self) }
            self.item = nil
        }
    }

    #if DEBUG
    static func preview(name: String = "", busy: Bool = false, error: String? = nil) -> some View {
        let user = UserMe(id: UUID(), username: "reader", email: "", fullName: name, avatarURL: nil)
        let model = EditProfileViewModel(user: user, save: AppDependencies().makeAuthViewModel().saveProfile)
        model.configurePreview(busy: busy, error: error)
        return EditProfileView(model: model)
    }

    private init(model: EditProfileViewModel) {
        _model = StateObject(wrappedValue: model)
    }
    #endif
}

#if DEBUG
#Preview("Без имени") { EditProfileView.preview() }
#Preview("Редактирование") { EditProfileView.preview(name: "Анна Петрова") }
#Preview("Загрузка") { EditProfileView.preview(busy: true) }
#Preview("Ошибка") { EditProfileView.preview(error: "Файл больше 5 МБ") }
#endif
