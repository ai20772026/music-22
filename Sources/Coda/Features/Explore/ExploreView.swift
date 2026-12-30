import SwiftUI

// CUSTOM: coda17-port / CUSTOM: coda18-port

// CUSTOM: coda02-port — five-tab Explore cards use provider capabilities and Coda-17 routes, including installed script providers.
struct ExploreView: View {
    @ObservedObject private var aggregate = AggregateMode.shared
    private var phoneLayout = PhonePageLayout()

    private var providers: [MusicProvider] { aggregate.browsingProviders }

    var body: some View {
        ScenePreservingScrollView {
            VStack(alignment: .leading, spacing: HomeLayout.sectionSpacing) {
                AppTabRootTitleHeader(pageGapBelow: HomeLayout.sectionSpacing + 8)
                ForEach(providers) { provider in
                    providerSection(provider)
                }
                if providers.isEmpty {
                    EmptyStateView(
                        icon: "safari",
                        title: "没有可探索的平台",
                        subtitle: "启用平台后，这里会按平台展示推荐歌单和排行榜"
                    )
                    .frame(maxWidth: .infinity, minHeight: 280)
                }
                PlayerClearanceSpacer()
            }
            .padding(.horizontal, phoneLayout.contentInset)
            .pageHeaderTopPadding(phoneLayout.contentInset)
            .appTabRootTitleLift(pageTopPadding: phoneLayout.contentInset)
        }
        .appTabRootNavigationTitle(String(localized: "探索"))
    }
    private func providerSection(_ provider: MusicProvider) -> some View {
        if provider.isBilibiliSearchProvider {
            return AnyView(bilibiliSection(provider))
        }
        let playlistSlots = provider.homeDiscoverySlots.filter {
            !provider.showsSongRows($0) && $0 != .radios
        }
        let recommendationTitle = LocalizedStringKey("推荐歌单")
        let recommendationDestination: Destination
        if let slot = playlistSlots.first {
            recommendationDestination = .aggregate(AggregatePage.discovery(provider, slot))
        } else if let shelf = (provider.platform as? any PlatformExplore)?.exploreShelves.first(where: {
            $0.feed == .recommended || $0.tier == .recommended
        }) {
            recommendationDestination = .providerPlaylistCategory(provider, shelf.title, shelf.feed)
        } else {
            recommendationDestination = .providerPlaylistCategories(provider)
        }

        return AnyView(VStack(alignment: .leading, spacing: Theme.Spacing.control) {
            Text(provider.name)
                .font(Theme.Typography.sectionTitle)
                .lineLimit(1)

            HStack(spacing: Theme.Spacing.control) {
                browseCard(recommendationTitle, icon: "sparkles", destination: recommendationDestination)
                if provider.platform is any PlatformExplore
                    || provider.supports(.searchPlaylists) {
                    browseCard("其他歌单", icon: "music.note.list", destination: .providerPlaylistCategories(provider))
                }
                if provider.supports(.toplists) {
                    browseCard("排行榜", icon: "chart.bar", destination: .providerToplists(provider))
                }
            }
        }
        .padding(Theme.Spacing.component)
        .foregroundStyle(.white)
        .background {
            GeometryReader { geometry in
                MusicAccountCardBackground(style: .flowing(provider), size: geometry.size)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous)
                .strokeBorder(.white.opacity(0.24), lineWidth: 0.5)
        }
        .accessibilityIdentifier("explore-provider-\(provider.rawValue)")
        )
    }

    private func bilibiliSection(_ provider: MusicProvider) -> some View {
        let canSearchVideos = provider.supports(.searchSongs)
        return AnyView(VStack(alignment: .leading, spacing: Theme.Spacing.control) {
            Text(provider.name)
                .font(Theme.Typography.sectionTitle)
                .lineLimit(1)

            HStack(spacing: Theme.Spacing.control) {
                if canSearchVideos {
                    browseCard(
                        "推荐歌单",
                        icon: "sparkles",
                        destination: .searchKind(SearchKindRoute(
                            query: "推荐歌单",
                            kind: .songs,
                            source: .platform(provider)
                        ))
                    )
                }
                if provider.supports(.searchPlaylists) || canSearchVideos {
                    browseCard(
                        "其他歌单",
                        icon: "music.note.list",
                        destination: .providerPlaylistCategories(provider)
                    )
                }
                if provider.supports(.toplists) {
                    browseCard("排行榜", icon: "chart.bar", destination: .providerToplists(provider))
                } else if canSearchVideos {
                    browseCard("排行榜", icon: "chart.bar", destination: .bilibiliCharts(provider))
                }
            }
            if !canSearchVideos && !provider.supports(.toplists)
                && !provider.supports(.searchPlaylists) {
                Text("该插件尚未提供视频搜索或排行榜能力")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(.white.opacity(0.82))
            }
        }
        .padding(Theme.Spacing.component)
        .foregroundStyle(.white)
        .background {
            GeometryReader { geometry in
                MusicAccountCardBackground(style: .flowing(provider), size: geometry.size)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous)
                .strokeBorder(.white.opacity(0.24), lineWidth: 0.5)
        }
        .accessibilityIdentifier("explore-bilibili-\(provider.rawValue)"))
    }

    private func browseCard(_ title: LocalizedStringKey, icon: String, destination: Destination) -> some View {
        NavigationLink(value: destination) {
            VStack(alignment: .leading, spacing: Theme.Spacing.control) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                Text(title)
                    .font(Theme.Typography.secondary.weight(.medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
            .padding(.horizontal, Theme.Spacing.component)
            .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}
