import SwiftUI

enum BilibiliExploreDirectories {
    static let playlists: [String] = []
    static let charts: [String] = []
}

struct BilibiliPlaylistCategoriesView: View {
    let provider: MusicProvider
    private var categories: [String] { BilibiliExploreDirectories.playlists }

    var body: some View {
        ScenePreservingScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.Spacing.small) {
                ForEach(categories, id: \.self) { category in
                    NavigationLink(value: searchDestination(category)) {
                        directoryRow(category)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, Theme.Spacing.component)
                }
                if categories.isEmpty {
                    EmptyStateView(icon: "music.note.list",
                                   title: "暂无可用歌单分类",
                                   subtitle: "当前 Bilibili 插件未提供其他歌单分类接口")
                        .padding(.vertical, Theme.Spacing.section)
                }
                PlayerClearanceSpacer()
            }
            .padding(.top, Theme.Spacing.component)
        }
        .navigationTitle("其他歌单")
    }

    private func searchDestination(_ query: String) -> Destination {
        .searchKind(SearchKindRoute(query: query, kind: .songs, source: .platform(provider)))
    }

    private func directoryRow(_ title: String) -> some View {
        HStack {
            Text(title)
                .font(Theme.Typography.body)
                .foregroundStyle(.primary)
                .lineLimit(2)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(Theme.Typography.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, Theme.Spacing.page)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .background(.ultraThinMaterial,
                    in: RoundedRectangle(cornerRadius: Theme.Radius.standard, style: .continuous))
    }
}

struct BilibiliChartsView: View {
    let provider: MusicProvider

    var body: some View {
        ScenePreservingScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.Spacing.small) {
                ForEach(BilibiliExploreDirectories.charts, id: \.self) { chart in
                    NavigationLink(value: searchDestination(chart)) {
                        HStack {
                            Text(chart)
                                .font(Theme.Typography.body)
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(Theme.Typography.caption)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, Theme.Spacing.page)
                        .frame(minHeight: 56)
                        .contentShape(Rectangle())
                        .background(.ultraThinMaterial,
                                    in: RoundedRectangle(cornerRadius: Theme.Radius.standard, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, Theme.Spacing.component)
                }
                if BilibiliExploreDirectories.charts.isEmpty {
                    EmptyStateView(icon: "chart.bar",
                                   title: "暂无可用排行榜",
                                   subtitle: "当前 Bilibili 插件未提供独立排行榜接口")
                        .padding(.vertical, Theme.Spacing.section)
                }
                PlayerClearanceSpacer()
            }
            .padding(.top, Theme.Spacing.component)
        }
        .navigationTitle("排行榜")
    }

    private func searchDestination(_ query: String) -> Destination {
        .searchKind(SearchKindRoute(query: query, kind: .songs, source: .platform(provider)))
    }
}
