import SwiftUI

struct ProfileHeaderView: View {
    let user: UserMe
    let edit: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            AvatarView(url: user.avatarURL, initials: user.initials, size: 74)
            VStack(alignment: .leading, spacing: 6) {
                if user.fullName.isEmpty == false {
                    Text(user.fullName).font(.system(size: 21, weight: .bold))
                }
                Text("@\(user.username)").font(.system(size: 15)).foregroundStyle(Theme.peach)
            }
            Spacer(minLength: 0)
            Button { edit() } label: { Image("v2Edit").resizable().frame(width: 21, height: 21) }
                .accessibilityLabel("Редактировать профиль")
                .labelStyle(.iconOnly)
                .foregroundStyle(Theme.accent).font(.system(size: 21, weight: .medium))
                .frame(minWidth: 44, minHeight: 44)
                .alignmentGuide(VerticalAlignment.center) { _ in 7 }
        }
        .padding(.vertical, 12)
    }
}

#if DEBUG
#Preview("Профиль") { MainView.preview(.profile, auth: .signedIn) }
#endif
