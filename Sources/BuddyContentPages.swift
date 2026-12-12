import AppKit
import SwiftUI

struct BuddyEmptyState: View {
    let symbol: String
    let title: String
    let detail: String
    var body: some View {
        VStack(spacing:14) {
            Image(systemName:symbol).font(.system(size:32,weight:.light)).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(title).font(.system(size:17,weight:.semibold))
            Text(detail).font(.system(size:13)).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth:380)
        }.padding(40).frame(maxWidth:.infinity,maxHeight:.infinity)
    }
}
