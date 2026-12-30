import SwiftUI

// CUSTOM: coda02-port - category rows come only from PlatformExplore or a real empty state.
struct ProviderPlaylistCategoriesView: View {
    let provider: MusicProvider
    @ObservedObject private var catalog = ExploreCatalog.shared

    private var categories: [ExploreCategory] { catalog.otherCategories(of: provider) }

    var body: some View {
        if provider.isBilibiliSearchProvider {
            BilibiliPlaylistCategoriesView(provider: provider)
        } else {
            categoryList
        }
    }

    private var categoryList: some View {
        ScenePreservingScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.Spacing.small) {
                ForEach(categories) { category in
                    if let feed = category.sources.first?.feed {
                        NavigationLink(value: Destination.providerPlaylistCategory(provider, category.title, feed)) {
                            HStack {
                                Text(category.title)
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
                }

                if categories.isEmpty {
                    ForEach(ProviderRecommendationCatalog.exploreOtherCategories(for: provider), id: \.self) { category in
                        NavigationLink(value: searchDestination(category)) {
                            HStack {
                                Text(category)
                                    .font(Theme.Typography.body)
                                    .foregroundStyle(.primary)
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(Theme.Typography.caption)
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, Theme.Spacing.page)
                            .frame(minHeight: 56)
                            .contentShape(Rectangle())
                            .background(.ultraThinMaterial,
                                        in: RoundedRectangle(cornerRadius: Theme.Radius.standard,
                                                             style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, Theme.Spacing.component)
                    }
                }

                if categories.isEmpty && ProviderRecommendationCatalog.exploreOtherCategories(for: provider).isEmpty {
                    EmptyStateView(icon: "music.note.list",
                                   title: provider.platform is any PlatformExplore
                                     ? "暂无其他公开歌单分类" : "该平台暂未提供歌单分类接口")
                        .padding(.vertical, Theme.Spacing.section)
                }
                PlayerClearanceSpacer()
            }
        }
        .navigationTitle("其他歌单")
        .task { await catalog.load() }
    }

    private func searchDestination(_ query: String) -> Destination {
        .searchKind(SearchKindRoute(query: query, kind: .playlists, source: .platform(provider)))
    }
}

struct ProviderPlaylistCategoryView: View {
    let provider: MusicProvider
    let title: String
    private let category: ExploreCategory
    private var phoneLayout = PhonePageLayout()
    @StateObject private var model: ExploreCategoryModel

    init(provider: MusicProvider, title: String, feed: ExploreFeed) {
        self.provider = provider
        self.title = title
        category = ExploreCategory(title: title, sources: [.init(provider: provider, feed: feed)])
        _model = StateObject(wrappedValue: ExploreCategoryModel())
    }

    var body: some View {
        ScenePreservingScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.Spacing.section) {
                CardGrid {
                    ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                        NavigationLink(value: Destination.playlist(item.playlist.id)) {
                            PlaylistCoverCard(playlist: item.playlist, badge: item.provider) {
                                Task { await ExplorePlayback.play(item.playlist) }
                            }
                        }
                        .buttonStyle(.cardPress)
                        .staggeredAppearance(index: index % 10,
                                             id: "provider-explore-\(provider.rawValue)-\(item.id)")
                    }
                }
                .padding(.horizontal, phoneLayout.contentInset)
                .pageHeaderTopPadding(8)

                if model.isLoading {
                    ProgressView().controlSize(.small)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Theme.Spacing.phonePage)
                } else if let error = model.errorMessage {
                    ErrorStateView(message: error) { Task { await model.loadMore() } }
                } else if model.hasMore {
                    Color.clear.frame(height: 1)
                        .onAppear { Task { await model.loadMore() } }
                } else if model.items.isEmpty, model.isSettled {
                    EmptyStateView(icon: "music.note.list", title: "暂无歌单")
                        .padding(.vertical, Theme.Spacing.section)
                }
                PlayerClearanceSpacer()
            }
        }
        .navigationTitle(LocalizedStringKey(title))
        .task(id: ExploreCategoryModel.refreshKey(of: category)) { await model.refresh(category) }
    }
}
