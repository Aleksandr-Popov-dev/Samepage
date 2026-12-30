import SwiftUI

struct AvatarView: View {
    let url: URL?
    let initials: String
    var size: CGFloat = 84

    var body: some View {
        AsyncImage(url: url) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Text(initials)
                .font(.system(size: size * 0.34, weight: .semibold))
                .foregroundStyle(Color(red: 1, green: 0.79, blue: 0.61))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(red: 0.34, green: 0.20, blue: 0.13))
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

#Preview("Инициалы") { AvatarView(url: nil, initials: "АП") }
#Preview("Без имени") { AvatarView(url: nil, initials: "А") }
