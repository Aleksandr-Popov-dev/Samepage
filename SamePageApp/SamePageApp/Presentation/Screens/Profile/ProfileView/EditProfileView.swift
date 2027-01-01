import PhotosUI
import SwiftUI

struct EditProfileView: View {
    private let close: () -> Void
    @FocusState private var focused: Bool
    @StateObject private var model: EditProfileViewModel
    @State private var item: PhotosPickerItem?

    init(user: UserMe, save: SaveProfileUseCase, close: @escaping () -> Void) {
        self.close = close
        _model = StateObject(wrappedValue: EditProfileViewModel(user: user, save: save))
    }

    var body: some View {
        ProfileOverlayView(title: "Редактировать профиль", close: close) {
            VStack(spacing: 0) {
                if let image = model.preview {
                    Image(decorative: image, scale: 1)
                        .resizable().scaledToFill().frame(width: 92, height: 92).clipShape(Circle())
                } else {
                    AvatarView(url: model.user.avatarURL, initials: model.user.initials, size: 92)
                }
                PhotosPicker(selection: $item, matching: .images, preferredItemEncoding: .current) {
                    Label { Text("Изменить фото") } icon: { Image("v2Camera").resizable().frame(width: 21, height: 21) }
                }
                .foregroundStyle(Theme.accent)
                .frame(minHeight: 44)
                .padding(.top, 6)
                .accessibilityLabel("Сменить аватар")
                TextField("Полное имя", text: Binding(get: { model.name }, set: model.setName))
                    .textContentType(.name)
                    .focused($focused)
                    .font(.body)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 50)
                    .background(.white.opacity(20/255), in: Capsule())
                    .overlay(Capsule().strokeBorder(focused ? Theme.accent : .white.opacity(0.18)))
                    .padding(.top, 22)
                if let error = model.error {
                    StatusMessage(text: error)
                }
                Button {
                    Task { if await model.save() { close() } }
                } label: {
                    Text(model.busy ? "Загрузка…" : "Сохранить").frame(maxWidth: .infinity)
                }
                .buttonStyle(ActionButtonStyle(overlay: true))
                .padding(.top, 16)
            }
            .padding(.top, 26)
        }
        .disabled(model.busy)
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
        close = {}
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
