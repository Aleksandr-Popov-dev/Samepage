import SwiftUI
import Testing
@testable import SamePageApp

@MainActor
struct TabNavigationTests {
    private let friend = AccountRoute.person(UUID())
    private let other = AccountRoute.person(UUID())
    @Test
    func latestNavigationWins() {
        let main = MainViewModel()
        main.select(.profile)
        #expect(main.direction == 1)
        main.select(.friends)
        main.select(.friends)
        #expect(main.direction == -1)
        let model = TabNavigationViewModel()
        model.open(.notifications)
        model.open(friend)
        #expect(model.entering)
        model.goBack()
        #expect(!model.entering && model.path == [.notifications])
        model.goBack()
        #expect(model.path.isEmpty)
    }

    @Test
    func separateStacksSectionsAndOffsets() {
        let friends = TabNavigationViewModel()
        let profile = TabNavigationViewModel()
        friends.setPath([friend])
        friends.select(.finished, for: friend)
        friends.setPosition(ScrollPosition(y: 180), for: friend)
        friends.rememberOffset(60, for: .friends)
        profile.select(.postponed, for: .profile)
        profile.setPosition(ScrollPosition(y: 40), for: .profile)
        #expect(profile.path.isEmpty)
        #expect(friends.path == [friend])
        #expect(friends.section(for: friend) == .finished)
        #expect(friends.section(for: other) == .reading)
        #expect(friends.position(for: friend).y == 180)
        friends.setPath([])
        friends.restorePosition(for: .friends)
        #expect(friends.position(for: .friends).y == 60)
        #expect(profile.section(for: .profile) == .postponed)
        #expect(profile.position(for: .profile).y == 40)
        friends.setPath([.notifications])
        #expect(friends.path == [.notifications])
    }

    @Test
    func closeWindowsAndCancelRemoval() {
        let model = TabNavigationViewModel()
        model.setPath([friend])
        model.confirmFriendRemoval(true)
        #expect(model.confirmsFriendRemoval)
        model.confirmFriendRemoval(false)
        for window in AccountSheet.allCases {
            model.present(window)
            #expect(model.sheet == window)
            if window == .ownBook {
                model.chooseFriend(true)
                #expect(model.choosesFriend)
                model.chooseFriend(false)
                model.confirmBookRemoval(true)
                #expect(model.confirmsBookRemoval)
                model.confirmBookRemoval(false)
                #expect(model.sheet == .ownBook)
            }
            model.present(nil)
            #expect(model.sheet == nil && model.path == [friend])
        }
    }

    @Test
    func allProfileSectionsAreIndependent() {
        let model = TabNavigationViewModel()
        for section in LibrarySection.allCases {
            model.select(section, for: friend)
            #expect(model.section(for: friend) == section)
            #expect(model.section(for: other) == .reading)
            #expect(model.section(for: .profile) == .reading)
        }
    }
}
