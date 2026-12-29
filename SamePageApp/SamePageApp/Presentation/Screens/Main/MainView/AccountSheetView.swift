import SwiftUI

struct AccountSheetView: View {
    let window: AccountSheet
    @ObservedObject var viewModel: TabNavigationViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            content(window)
                .navigationDestination(isPresented: Binding(
                    get: { viewModel.choosesFriend }, set: viewModel.chooseFriend
                )) {
                    content(.chooseFriend)
                }
        }
        .presentationDetents([.medium, .large])
        .alert("Удалить книгу из библиотеки?", isPresented: Binding(
            get: { viewModel.confirmsBookRemoval }, set: viewModel.confirmBookRemoval
        )) {
            Button("Отмена", role: .cancel) { viewModel.confirmBookRemoval(false) }
        } message: {
            Text("Прогресс чтения сбросится.")
        }
    }

    private func content(_ route: AccountSheet) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(route.title)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                if route == .ownBook {
                    Button("Порекомендовать", systemImage: "paperplane") {
                        viewModel.chooseFriend(true)
                    }
                    Button("Удалить", systemImage: "trash", role: .destructive) {
                        viewModel.confirmBookRemoval(true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Закрыть", systemImage: "xmark") { dismiss() }
            }
        }
    }
}

#Preview("Редактирование") { AccountSheetView(window: .edit, viewModel: TabNavigationViewModel()) }
#Preview("Выгрузка") { AccountSheetView(window: .folder, viewModel: TabNavigationViewModel()) }
#Preview("Своя книга") { AccountSheetView(window: .ownBook, viewModel: TabNavigationViewModel()) }
#Preview("Чужая книга") { AccountSheetView(window: .otherBook, viewModel: TabNavigationViewModel()) }
#Preview("Выбор книги") { AccountSheetView(window: .chooseBook, viewModel: TabNavigationViewModel()) }
#Preview("Выбор друга") { AccountSheetView(window: .chooseFriend, viewModel: TabNavigationViewModel()) }
