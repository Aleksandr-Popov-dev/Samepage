import SwiftUI

struct AvatarView: View {
    let url: URL?
    let initials: String

    var body: some View {
        AsyncImage(url: url) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Text(initials)
                .font(.title.bold())
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.orange)
        }
        .frame(width: 84, height: 84)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

#Preview("Инициалы") { AvatarView(url: nil, initials: "АП") }
#Preview("Без имени") { AvatarView(url: nil, initials: "А") }
