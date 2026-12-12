import SwiftUI

struct GeneralUpdatesView:View {
    @ObservedObject var updates:UpdateManager
    let minimumHeight: CGFloat
    var body:some View {
        GeneralSection(L("更新", "Updates"),symbol:"arrow.triangle.2.circlepath",minimumHeight:minimumHeight) {
            VStack(alignment:.leading,spacing:12) {
                HStack(spacing:12) {
                    Text(updates.currentVersion).font(BuddyLayout.number)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .accessibilityLabel(L("当前版本：", "Installed version: ")+updates.currentVersion)
                    Spacer(minLength:8)
                    Button {updates.check(manual:true)} label:{
                        Label(updates.checking ? L("检查中…", "Checking…") : L("检查更新", "Check for updates"),systemImage:"arrow.clockwise")
                            .font(.system(size:13,weight:.medium)).padding(.vertical,4).fixedSize()
                    }.buttonStyle(.borderedProminent).tint(BuddyPalette.solid).disabled(updates.checking || updates.installing)
                }.frame(minHeight:55)
                Divider()
                GeneralPreferenceRow(title:L("接收 Beta 更新", "Receive Beta updates"),detail:L("包含正式版与测试版。", "Include stable and Beta releases."),selection:Binding(get:{updates.includesBeta},set:{updates.setIncludesBeta($0)}))
                    .frame(minHeight:55).disabled(updates.installing)
                if let release=updates.available {
                    VStack(alignment:.leading,spacing:10) {
                        Label(L("可更新至 \(release.tagName)", "Update available: \(release.tagName)"),systemImage:"arrow.down.circle")
                            .font(.system(size:13,weight:.medium)).fixedSize(horizontal:false,vertical:true)
                        HStack(spacing:12) {
                            Button(L("更新说明", "Release notes")) {updates.openRelease()}.buttonStyle(.link)
                            Spacer(minLength:0)
                            Button(updates.installing ? L("更新中…", "Updating…") : updates.installFailed ? L("重试更新", "Retry update") : L("下载更新", "Download update")) {updates.installAvailable()}
                                .buttonStyle(.borderedProminent).disabled(updates.installing)
                        }
                    }.padding(14).background(BuddyPalette.selection,in:RoundedRectangle(cornerRadius:10))
                }
                Spacer(minLength:0)
                if let checked=updates.lastSuccessfulCheckAt {
                    Divider()
                    Text(L("最近检查 ", "Last checked ")+checked.formatted(date:.abbreviated,time:.shortened))
                        .font(.system(size:12)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
                if let detail=updates.detailMessage {
                    Text(detail).font(.system(size:12)).foregroundStyle(updates.installFailed ? BuddyPalette.destructive : BuddyPalette.secondary)
                        .fixedSize(horizontal:false,vertical:true)
                }
                if let retry=updates.nextRetryAt {
                    Text(L("下次重试 ", "Next retry ")+retry.formatted(date:.abbreviated,time:.shortened))
                        .font(.system(size:12)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
            }
        }
    }
}
