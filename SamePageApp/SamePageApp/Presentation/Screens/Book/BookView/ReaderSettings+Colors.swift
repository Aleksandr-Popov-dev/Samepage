import SwiftUI

extension ReaderSettings {
    var paperColor: Color { light ? Color(red: 250/255, green: 246/255, blue: 239/255) : .black }
    var inkColor: Color { light ? Color(red: 41/255, green: 35/255, blue: 29/255) : Theme.paper }
    var counterColor: Color {
        light ? Color(red: 113/255, green: 104/255, blue: 95/255) : Color(red: 166/255, green: 165/255, blue: 163/255)
    }
}
