import AppKit
import SwiftUI

struct GeneralSection<Content: View>: View {
    let title: String
    let symbol: String
    let minimumHeight: CGFloat
    let content: Content
    init(_ title: String,symbol: String,minimumHeight:CGFloat = 0,@ViewBuilder content: () -> Content) {
        self.title=title;self.symbol=symbol;self.minimumHeight=minimumHeight;self.content=content()
    }
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            BuddySectionTitle(title: title, symbol: symbol)
            Divider()
            content.frame(maxWidth: .infinity, minHeight: max(0, minimumHeight - 106), alignment: .topLeading)
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: minimumHeight, maxHeight: .infinity, alignment: .topLeading)
        .buddySurface()
    }
}

struct GeneralPreferenceRow: View {
    let title: String
    let detail: String
    var selection: Binding<Bool>
    var body: some View {
        HStack(spacing:20) {
            VStack(alignment:.leading,spacing:5) {
                Text(title).font(.system(size:15,weight:.medium)).fixedSize(horizontal:false,vertical:true)
                Text(detail).font(.system(size:12)).foregroundStyle(BuddyPalette.secondary).lineSpacing(3)
                    .fixedSize(horizontal:false,vertical:true)
            }.frame(maxWidth:.infinity,alignment:.leading)
            Toggle(title,isOn:selection).labelsHidden().toggleStyle(OverviewSwitchStyle(title:title))
                .accessibilityHint(detail).help(detail)
        }.frame(minHeight:40)
    }
}
