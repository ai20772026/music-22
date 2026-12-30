import SwiftUI

// CUSTOM: coda17-port / CUSTOM: coda18-port

// CUSTOM: coda02-port — replace the iOS recommendation feed layout with Coda-02's provider cards while reusing Coda-17 services and routes.
struct IOSAggregateRecommendationPage: View {
    @ObservedObject var model: AggregateHomeModel
    @ObservedObject private var mode = AggregateMode.shared
    @Environment(\.colorScheme) private var colorScheme
    private var phoneLayout = PhonePageLayout()

    init(model: AggregateHomeModel) {
        self.model = model
    }

    private var featuresByProvider: [MusicProvider: [AggregateFeature]] {
        Dictionary(
            grouping: model.featureSlots.compactMap(\.feature).filter { $0.playlistID == nil },
            by: \.provider
        )
    }

    var body: some View {
        ScenePreservingScrollView {
            VStack(alignment: .leading, spacing: HomeLayout.sectionSpacing) {
                AppTabRootTitleHeader(pageGapBelow: HomeLayout.sectionSpacing + 8)
                VStack(alignment: .leading, spacing: HomeLayout.sectionSpacing) {
                    if mode.browsingProviders.isEmpty {
                        EmptyStateView(
                            icon: "square.stack.3d.up.slash",
                            title: "还没有启用的平台",
                            subtitle: "启用音乐平台后，这里会显示对应的推荐卡片"
                        )
                        .frame(maxWidth: .infinity, minHeight: 280)
                    } else {
                        ForEach(model.homes) { home in
                            IOSProviderRecommendationCard(
                                home: home,
                                features: featuresByProvider[home.provider] ?? []
                            )
                        }
                    }
                    PlayerClearanceSpacer()
                }
                .padding(.horizontal, phoneLayout.contentInset)
            }
            .pageHeaderTopPadding(phoneLayout.contentInset - 8)
            .appTabRootTitleLift(pageTopPadding: phoneLayout.contentInset - 8)
            .padding(.bottom, phoneLayout.contentInset - 8)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .environment(\.denseTrackRows, true)
        .environment(\.isRecommendationSurface, true)
        .background(CustomBackgroundPageSurface(fallback: Theme.LikedMusic.background(colorScheme), clearsOnMac: false))
        .onAppear { model.sync() }
    }
}

private struct IOSProviderRecommendationCard: View {
    let home: AggregateProviderHome
    let features: [AggregateFeature]

    @Environment(\.openDestination) private var openDestination
    @ObservedObject private var player = PlayerService.shared

    private var provider: MusicProvider { home.provider }

    private var isLoadingRecommendations: Bool {
        let hasSongDiscovery = provider.homeModules.contains { module in
            guard case .discovery(let slot) = module else { return false }
            return provider.showsSongRows(slot)
        }
        return home.isLoadingDaily || home.isLoadingScenes || home.isLoadingCatalog
            || home.suggestions.isLoading || (hasSongDiscovery && home.discovery.isLoading)
    }

    private var options: [AggregateFeature] {
        if provider.isBilibiliSearchProvider {
            return bilibiliOptions
        }
        return features.filter { $0.playlistID == nil }
    }

    private var bilibiliOptions: [AggregateFeature] {
        guard provider.supports(.searchSongs) else { return [] }
        let entries = [
            ("每日音乐推荐", "sun.max.fill", "每日音乐推荐"),
            ("宝藏音乐推荐", "sparkles", "宝藏音乐推荐"),
            ("热门歌曲", "flame.fill", "热门歌曲"),
            ("宝藏歌曲", "music.note", "宝藏歌曲"),
            ("音乐合集", "square.stack.fill", "音乐合集"),
            ("精选音乐", "sparkles.rectangle.stack", "精选音乐")
        ]
        return entries.map { title, _, query in
            AggregateFeature(
                id: "bilibili-search:\(provider.rawValue):\(query)",
                provider: provider,
                coverURL: nil,
                headline: title,
                caption: String(localized: "视频搜索"),
                detail: provider.name,
                action: .open(.searchKind(SearchKindRoute(
                    query: query,
                    kind: .songs,
                    source: .platform(provider)
                )))
            )
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.control) {
            Text(provider.name)
                .font(Theme.Typography.cardTitle)
                .lineLimit(1)

            if options.isEmpty {
                if provider.isBilibiliSearchProvider {
                    Text("该插件尚未提供视频搜索能力")
                        .font(Theme.Typography.secondary)
                        .foregroundStyle(.white.opacity(0.82))
                        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
                } else if isLoadingRecommendations {
                    VStack(spacing: Theme.Spacing.small) {
                        ForEach(0..<4, id: \.self) { _ in
                            SkeletonView(cornerRadius: Theme.Radius.standard)
                                .frame(height: 44)
                        }
                    }
                    .accessibilityLabel("正在加载推荐")
                } else {
                    Text("该平台暂未提供推荐功能")
                        .font(Theme.Typography.secondary)
                        .foregroundStyle(.white.opacity(0.82))
                        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
                }
            } else {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())],
                          spacing: Theme.Spacing.small) {
                    ForEach(options) { feature in
                        option(feature)
                    }
                }
            }

        }
        .padding(Theme.Spacing.component)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .foregroundStyle(.white)
        .background {
            GeometryReader { proxy in
                MusicAccountCardBackground(style: .flowing(provider), size: proxy.size)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.cover, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.cover, style: .continuous)
                .strokeBorder(.white.opacity(0.28), lineWidth: 0.5)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recommendation-provider-\(provider.rawValue)")
    }

    private func option(_ feature: AggregateFeature) -> some View {
        Button {
            if case .open(.aggregate(.daily(_))) = feature.action,
               !Self.directDailyProviders.contains(provider.rawValue) {
                openDestination(.aggregate(.daily(provider)))
            } else if case .open(let destination) = feature.action,
                      feature.tracks.isEmpty, feature.playlistID == nil {
                openDestination(destination)
            } else {
                play(feature)
            }
        } label: {
            VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                Image(systemName: icon(for: feature))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                Text(feature.headline)
                    .font(Theme.Typography.caption.weight(.medium))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .padding(.horizontal, Theme.Spacing.small)
            .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: Theme.Radius.standard))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.standard)
                    .strokeBorder(.white.opacity(0.16), lineWidth: 0.5)
            }
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.standard))
        }
        .buttonStyle(.plain)
        .contextMenu {
            if canPlay(feature) {
                Button("播放", systemImage: "play.fill") { play(feature) }
            }
        }
        .accessibilityLabel("\(provider.name)，\(feature.headline)")
    }

    private static let directDailyProviders: Set<String> = ["qq", "kugou"]

    private func canPlay(_ feature: AggregateFeature) -> Bool {
        switch feature.action {
        case .fm, .qqScene, .qishuiScene(_), .platformScene(_, _), .roamingMode(_, _), .similarArtists(_):
            return true
        case .open:
            return !feature.tracks.isEmpty || feature.playlistID != nil
        }
    }

    private func play(_ feature: AggregateFeature) {
        switch feature.action {
        case .fm(let provider):
            player.startFM(provider: provider)
        case .qqScene:
            player.startFM(provider: .qq, qqScene: .guessYouLike)
        case .qishuiScene(let scene):
            player.playQishuiScene(scene)
        case .platformScene(let provider, let scene):
            AggregateFeaturePlayback.playScene(provider: provider, scene: scene)
        case .roamingMode(let provider, let modeID):
            AggregateFeaturePlayback.playMode(provider: provider, modeID: modeID)
        case .similarArtists(let provider):
            AggregateFeaturePlayback.playSimilarArtists(provider: provider)
        case .open(let destination):
            if !feature.tracks.isEmpty {
                player.play(tracks: feature.tracks, source: .none, isRecommendation: true)
            } else if let id = feature.playlistID {
                player.play(context: .playlist(id: id, name: feature.headline), isRecommendation: true)
            } else {
                openDestination(destination)
            }
        }
    }

    private func icon(for feature: AggregateFeature) -> String {
        switch feature.action {
        case .fm, .qqScene, .qishuiScene(_), .platformScene(_, _), .roamingMode(_, _): "waveform"
        case .similarArtists(_): "person.2.wave.2"
        case .open(.aggregate(.daily(_))): "sun.max"
        case .open(.radarPlaylist): "dot.radiowaves.left.and.right"
        case .open(.providerToplists): "chart.bar"
        default: "music.note.list"
        }
    }
}
