import SwiftUI

struct ProfileHeaderView: View {
    let user: UserMe
    let edit: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            AvatarView(url: user.avatarURL, initials: user.initials)
            VStack(alignment: .leading, spacing: 6) {
                if user.fullName.isEmpty == false {
                    Text(user.fullName).font(.title2.bold())
                }
                Text("@\(user.username)").foregroundStyle(.orange)
            }
            Spacer()
            Button("Редактировать профиль", systemImage: "pencil", action: edit)
                .labelStyle(.iconOnly)
                .tint(.orange)
                .frame(minWidth: 44, minHeight: 44)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

#if DEBUG
#Preview("Профиль") { MainView.preview(.profile, auth: .signedIn) }
#endif
