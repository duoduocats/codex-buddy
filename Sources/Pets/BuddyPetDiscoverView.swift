import SwiftUI
import AppKit

struct PetTileImage: View {
    let theme: PetTheme
    let store: ThemeStoreModel
    let thumbnails: PetGridThumbnails
    @State private var loaded:(key:String,image:NSImage)?
    var body: some View {
        let key=PetThumbnailLoader.key(for:theme) ?? theme.id
        let image=(loaded?.key == key ? loaded?.image:nil) ?? store.cachedThumbnail(for:theme)
        Group {
            if let image { Image(nsImage:image).resizable().scaledToFit() }
            else {
                Image(systemName:"pawprint.fill").font(.system(size:28)).foregroundStyle(BuddyPalette.muted.opacity(0.35))
                    .onReceive(thumbnails.ready) { received in
                        if received == key, let image=store.cachedThumbnail(for:theme) { loaded=(key,image) }
                    }
            }
        }.accessibilityHidden(true).onDisappear { loaded=nil }
    }
}

struct BuddyPetDiscoverView:View {
    @ObservedObject var store:ThemeStoreModel
    @ObservedObject var results:PetQueryModel
    let request:PetSearchRequest
    let viewportHeight:CGFloat
    @StateObject private var thumbnails = PetGridThumbnails()

    var body:some View {
        LazyVStack(alignment:.leading,spacing:12) {
            if !store.sourceErrors.isEmpty || (!store.loading && !store.cachedSources.isEmpty) {
                Label(L("部分来源未更新，可在来源页重试。", "Some sources could not update. Retry in Sources."),systemImage:"wifi.exclamationmark")
                    .font(BuddyLayout.caption).foregroundStyle(BuddyPalette.secondary)
            }
            if store.statisticsUnavailable {
                Text(L("热度暂未更新，浏览与安装不受影响。", "Popularity could not update. Browsing remains available."))
                    .font(BuddyLayout.caption).foregroundStyle(BuddyPalette.secondary)
            }
            if results.themes.isEmpty || results.completed?.favoritesOnly != request.favoritesOnly {
                empty
            } else {
                let items=results.themes
                LazyVGrid(columns:[GridItem(.adaptive(minimum:PetGridWindow.minimumWidth,maximum:315),spacing:PetGridWindow.gap)],spacing:PetGridWindow.gap) {
                    ForEach(items.indices,id:\.self) { index in
                        let theme=items[index]
                        PetStoreCard(theme:theme,store:store,thumbnails:thumbnails,artwork:PetGridWindow.artwork(height:viewportHeight),
                                     favorite:store.isFavorite(theme),
                                     installed:store.isInstalled(theme),source:store.sourceName(theme.sourceID),
                                     stats:store.statistics(for:theme),tags:store.tagStore?.tags(for:theme).prefix(3).map { $0.label.text }.joined(separator:" · ") ?? "")
                    }
                }.onGeometryChange(for:CGRect.self) { proxy in
                    let frame=proxy.frame(in:.named("pet-viewport"))
                    return CGRect(x:0,y:-frame.minY,width:frame.width,height:viewportHeight)
                } action: { rect in thumbnails.scroll(to:rect) }
            }
        }
            .task(id:store.visible ? request : nil) {
                guard store.visible else { thumbnails.stop();return }
                await results.load(request,store:store)
                guard !Task.isCancelled,store.visible,results.completed == request else { return }
                thumbnails.display(results.themes,store:store)
            }
            .onDisappear { thumbnails.stop() }
            .onChange(of:store.loading) { loading in
                if loading && store.visible {
                    thumbnails.stop()
                    thumbnails.display(results.themes,store:store)
                }
            }
    }

    private var empty:some View {
        let loading = results.completed != request || (store.loading && !request.favoritesOnly)
        let saved = request.favoritesOnly && request.query.isEmpty && request.sourceID.isEmpty
        return VStack(spacing:12) {
            if loading {
                ProgressView().controlSize(.small)
                Text(L("正在载入宠物…", "Loading pets…")).font(BuddyLayout.caption)
            } else {
                Image(systemName:saved ? "bookmark" : "magnifyingglass").font(.system(size:30))
                Text(saved ? L("还没有收藏", "No favorites yet") : L("没有匹配的宠物", "No matching pets"))
                    .font(BuddyLayout.sectionTitle).foregroundStyle(BuddyPalette.ink)
                Text(saved ? L("点击宠物卡片上的书签，收藏到这台 Mac。", "Bookmark a pet to save it on this Mac.") : L("换个关键词或来源试试。", "Try another keyword or source."))
                    .font(BuddyLayout.caption)
            }
        }.foregroundStyle(BuddyPalette.secondary).frame(maxWidth:.infinity).padding(.vertical,96)
    }
}

struct PetStatisticsNote:View {
    @ObservedObject var store:ThemeStoreModel
    var body:some View {
        VStack(alignment:.leading,spacing:6) {
            Text(L("数据来自 Codex Pet Gallery 的公开统计，仅代表该来源记录，不是全球使用量。", "Public counters from Codex Pet Gallery reflect that source’s records, not worldwide usage."))
            if let date=store.statisticsDate { Text(snapshotLabel(date)) }
            Text(L("其他来源的主题未提供统计时显示为未知。", "Counters remain unknown when another source has not provided them."))
        }.font(.system(size:11)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
    }
    private func snapshotLabel(_ date:Date) -> String {
        let formatter=DateFormatter();formatter.locale=Locale.autoupdatingCurrent;formatter.timeZone=TimeZone.autoupdatingCurrent
        formatter.dateStyle = .medium;formatter.timeStyle = .short
        let zone=formatter.timeZone.abbreviation(for:date) ?? formatter.timeZone.identifier
        return L("统计快照：", "Snapshot: ")+formatter.string(from:date)+" "+zone+(store.statisticsCached ? L(" · 本机缓存", " · cached") : "")
    }
}

struct PetPopularityLine:View {
    var stats:PetPopularity?
    var body:some View {
        HStack(spacing:10) {
            if let installs=stats?.installs {
                Label(installs.formatted(),systemImage:"arrow.down")
                    .help(L("来源记录的安装次数", "Installs recorded by the source"))
                    .accessibilityLabel(L("来源安装记录：\(installs.formatted())", "Source-recorded installs: \(installs.formatted())"))
            }
            if let likes=stats?.likes {
                Label(likes.formatted(),systemImage:"heart")
                    .help(L("来源记录的喜欢次数", "Likes recorded by the source"))
                    .accessibilityLabel(L("来源喜欢：\(likes.formatted())", "Source-recorded likes: \(likes.formatted())"))
            }
            if stats?.installs == nil && stats?.likes == nil {
                Text("—").help(L("来源暂未提供热度", "Source popularity unavailable"))
                    .accessibilityLabel(L("来源暂未提供热度", "Source popularity unavailable"))
            }
        }.font(.system(size:11)).monospacedDigit().foregroundStyle(.secondary)
    }
}

struct PetFavoriteButton:View {
    let theme:PetTheme
    let store:ThemeStoreModel
    let favorite:Bool
    var body:some View {
        Button { store.toggleFavorite(theme) } label:{
            Image(systemName:favorite ? "bookmark.fill" : "bookmark")
                .font(.system(size:14,weight:.medium)).frame(width:32,height:32).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .foregroundStyle(favorite ? BuddyPalette.accent : BuddyPalette.secondary)
            .help(favorite ? L("取消本地收藏", "Remove local favorite") : L("收藏到这台 Mac", "Save on this Mac"))
            .accessibilityLabel(favorite ? L("取消收藏 \(theme.name)", "Unsave \(theme.name)") : L("收藏 \(theme.name)", "Save \(theme.name)"))
    }
}

// Only the parent observes the store. Cards receive the values they display.
private struct PetStoreCard: View {
    let theme:PetTheme
    let store:ThemeStoreModel
    let thumbnails:PetGridThumbnails
    let artwork:CGFloat
    let favorite:Bool
    let installed:Bool
    let source:String
    let stats:PetPopularity?
    let tags:String
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tint:Color {
        let hue=theme.remoteID.utf8.reduce(0) { ($0 &* 31) &+ Int($1) } & 3
        return [BuddyPalette.accent, BuddyPalette.positive, BuddyPalette.scenario, Color.indigo][hue]
    }

    var body: some View {
        let shape=RoundedRectangle(cornerRadius:BuddyLayout.radius,style:.continuous)
        ZStack(alignment:.topTrailing) {
            Button { store.select(theme) } label: {
                VStack(alignment:.leading,spacing:0) {
                    PetTileImage(theme:theme,store:store,thumbnails:thumbnails)
                        .scaleEffect(hovering && !reduceMotion ? 1.05 : 1)
                        .padding(.top,24).padding(.bottom,8)
                        .frame(maxWidth:.infinity).frame(height:artwork)
                        .background(tint.opacity(hovering ? 0.14 : 0.085))
                        .overlay(alignment:.topLeading) {
                            if !tags.isEmpty {
                                Text(tags).font(.system(size:11,weight:.medium)).foregroundStyle(BuddyPalette.secondary)
                                    .lineLimit(1).padding(.leading,14).padding(.top,12).padding(.trailing,48)
                            }
                        }
                    VStack(alignment:.leading,spacing:4) {
                        HStack(spacing:6) {
                            Text(theme.name).font(.system(size:15,weight:.semibold)).lineLimit(1)
                            if installed {
                                Image(systemName:"checkmark.circle.fill").foregroundStyle(BuddyPalette.positive)
                                    .accessibilityLabel(L("已安装", "Installed")).help(L("已安装", "Installed"))
                            }
                        }.frame(height:19)
                        HStack(spacing:8) {
                            Text(source).font(.system(size:12)).foregroundStyle(BuddyPalette.secondary).lineLimit(1)
                            Spacer(minLength:0)
                            if let stats { PetPopularityLine(stats:stats).lineLimit(1).layoutPriority(1) }
                        }.frame(height:16)
                    }.padding(.horizontal,14).frame(height:PetGridWindow.caption)
                }.frame(maxWidth:.infinity,alignment:.leading).contentShape(shape)
            }.buttonStyle(.plain).help(theme.name+" · "+theme.author+" · "+source)
            PetFavoriteButton(theme:theme,store:store,favorite:favorite)
                .background(BuddyPalette.surface.opacity(0.9),in:Circle()).padding(8)
        }
        .background(BuddyPalette.surface).clipShape(shape)
        .overlay(shape.strokeBorder(hovering ? BuddyPalette.accent : BuddyPalette.hairline,lineWidth:1).allowsHitTesting(false))
        .onHover { hovering = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration:0.14),value:hovering)
    }
}
