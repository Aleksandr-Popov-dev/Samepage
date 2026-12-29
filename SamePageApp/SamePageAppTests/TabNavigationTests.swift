import SwiftUI
import Testing
@testable import SamePageApp

@MainActor
struct TabNavigationTests {
    @Test
    func separateStacksSectionsAndOffsets() {
        let friends = TabNavigationViewModel()
        let profile = TabNavigationViewModel()
        friends.setPath([.friendProfile])
        friends.select(.finished, for: .friendProfile)
        friends.setPosition(ScrollPosition(y: 180), for: .friendProfile)
        friends.rememberOffset(60, for: .friends)
        profile.select(.postponed, for: .profile)
        profile.setPosition(ScrollPosition(y: 40), for: .profile)
        #expect(profile.path.isEmpty)
        #expect(friends.path == [.friendProfile])
        #expect(friends.section(for: .friendProfile) == .finished)
        #expect(friends.section(for: .otherProfile) == .reading)
        #expect(friends.position(for: .friendProfile).y == 180)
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
        model.setPath([.friendProfile])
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
            #expect(model.sheet == nil && model.path == [.friendProfile])
        }
    }

    @Test
    func allProfileSectionsAreIndependent() {
        let model = TabNavigationViewModel()
        for section in LibrarySection.allCases {
            model.select(section, for: .friendProfile)
            #expect(model.section(for: .friendProfile) == section)
            #expect(model.section(for: .otherProfile) == .reading)
            #expect(model.section(for: .profile) == .reading)
        }
    }
}
