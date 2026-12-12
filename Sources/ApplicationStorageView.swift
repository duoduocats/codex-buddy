import SwiftUI

struct ApplicationStorageView: View {
    @ObservedObject var storage: ApplicationStorageModel
    @ObservedObject var pets: BuddyPetsController
    @ObservedObject var updates: UpdateManager
    var minimumHeight:CGFloat = 0
    var body: some View {
        GeneralSection(L("应用数据", "Application data"),symbol:"internaldrive",minimumHeight:minimumHeight) {
            VStack(alignment:.leading,spacing:16) {
                VStack(alignment:.leading,spacing:6) {
                    Text(storage.snapshot.map { size($0.totalBytes) } ?? "—")
                        .font(BuddyLayout.number)
                        .accessibilityLabel(L("本机占用：", "Local storage: ")+(storage.snapshot.map {size($0.totalBytes)} ?? "—"))
                    Text(L("保留个人数据与用量历史。", "Keep personal data and usage history."))
                        .font(.system(size:12)).foregroundStyle(BuddyPalette.secondary).fixedSize(horizontal:false,vertical:true)
                }
                if let snapshot = storage.snapshot, snapshot.totalBytes > 0 {
                    StorageDistribution(snapshot: snapshot)
                }
                VStack(spacing:0) {
                    row(L("应用本体", "Application"),color:BuddyPalette.line,bytes:storage.snapshot?.applicationBytes)
                    Divider()
                    row(L("设置与消息记录", "Settings and message history"),color:BuddyPalette.muted,bytes:storage.snapshot?.dataBytes)
                    Divider()
                    row(L("宠物目录缓存", "Pet catalog cache"),color:BuddyPalette.positive,bytes:storage.snapshot?.cacheBytes)
                    Divider()
                    row(L("标签缓存", "Tag cache"),color:BuddyPalette.scenario,bytes:storage.snapshot?.tagBytes)
                    Divider()
                    row(L("额度历史", "Quota history"),color:.purple,bytes:storage.snapshot?.forecastBytes)
                }
                Spacer(minLength:0)
                HStack(spacing:12) {
                    Button { storage.clear(using:pets) } label: {
                        Label(storage.clearing ? L("清理中…", "Clearing…") : L("清理缓存", "Clear cache"),systemImage:"trash")
                            .font(.system(size:13,weight:.semibold)).padding(.horizontal,9).padding(.vertical,7)
                    }.buttonStyle(.bordered).disabled(storage.clearing || storage.loading || pets.modifyingLocalLibrary || updates.installing)
                    Spacer(minLength:8)
                    if storage.loading || storage.clearing { ProgressView().controlSize(.small) }
                    Button { storage.refresh() } label: {
                        Image(systemName:"arrow.clockwise").frame(width:32,height:32).contentShape(Rectangle())
                    }.buttonStyle(.bordered).disabled(storage.loading || storage.clearing)
                        .accessibilityLabel(L("刷新数据大小", "Refresh data sizes"))
                        .help(L("刷新数据大小", "Refresh data sizes"))
                }
                if let message=storage.message {
                    Text(message).font(.system(size:12)).foregroundStyle(BuddyPalette.secondary).fixedSize(horizontal:false,vertical:true)
                }
            }
        }
    }
    private func row(_ title: String,color:Color,bytes: Int64?) -> some View {
        HStack(spacing:9) {
            Circle().fill(color).frame(width:8,height:8).accessibilityHidden(true)
            Text(title).font(.system(size:13)).foregroundStyle(BuddyPalette.secondary).fixedSize(horizontal:false,vertical:true)
                .frame(maxWidth:.infinity,alignment:.leading)
            Text(bytes.map(size) ?? "—").font(.system(size:13)).monospacedDigit().fixedSize()
        }.frame(minHeight: max(35, minimumHeight * 0.084))
    }
    private func size(_ bytes: Int64) -> String { ByteCountFormatter.string(fromByteCount:bytes,countStyle:.file) }
}

private struct StorageDistribution: View {
    let snapshot: ApplicationStorageSnapshot
    var body: some View {
        let parts: [(Int64, Color)] = [
            (snapshot.applicationBytes, BuddyPalette.line), (snapshot.dataBytes, BuddyPalette.muted),
            (snapshot.cacheBytes, BuddyPalette.positive), (snapshot.tagBytes, BuddyPalette.scenario),
            (snapshot.forecastBytes, .purple)
        ]
        GeometryReader { proxy in
            HStack(spacing: 0) {
                ForEach(parts.indices, id: \.self) { i in
                    Rectangle().fill(parts[i].1)
                        .frame(width: proxy.size.width * CGFloat(parts[i].0) / CGFloat(snapshot.totalBytes))
                }
            }.clipShape(Capsule())
        }.frame(height: 8).accessibilityHidden(true)
    }
}
