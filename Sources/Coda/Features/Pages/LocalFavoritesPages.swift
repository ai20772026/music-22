import SwiftUI

// CUSTOM: coda17-port

// CUSTOM: coda02-port — local song and album favorites pages backed by Coda-17 stores.
struct LocalTrackFavoritesView: View {
    @ObservedObject private var favorites = LocalTrackFavoritesStore.shared
    @State private var filter = ""
    @State private var sort = MusicLibrarySort.original

    private var displayedTracks: [Track] { sort.tracks(favorites.tracks, matching: filter) }
    private var playableTracks: [Track] { displayedTracks.filter { !$0.isLocalOnly } }

    var body: some View {
        TrackListScrollView(trackIDs: displayedTracks.map(\.id), style: .compact,
                            spacing: Theme.Spacing.component) {
            VStack(alignment: .leading, spacing: Theme.Spacing.component) {
                MusicLibraryHeader(title: "本地收藏夹", icon: "bookmark.fill",
                                   tracks: favorites.tracks, filter: $filter, sort: $sort) {
                    playDisplayedTracks()
                }
                if let error = favorites.loadError, favorites.tracks.isEmpty {
                    ErrorStateView(message: "本地收藏夹读取失败：\(error)") {
                        favorites.reload()
                    }
                }
                if favorites.tracks.isEmpty && favorites.loadError == nil {
                    EmptyStateView(icon: "bookmark", title: "本地收藏夹还是空的",
                                   subtitle: "从“我的”页导入洛雪歌单，或在歌曲菜单中添加")
                        .frame(minHeight: 300)
                }
                if let error = favorites.loadError, !favorites.tracks.isEmpty {
                    Text("本地收藏夹刷新失败，正在显示上次读取的数据：\(error)")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } rows: { _ in
            LazyVStack(spacing: 0) {
                ForEach(displayedTracks) { track in
                    LocalFavoriteTrackRow(track: track) {
                        do {
                            try favorites.remove(track)
                        } catch {
                            ToastCenter.shared.show("移除本地收藏失败：\(error.localizedDescription)")
                        }
                    } play: {
                        guard !track.isLocalOnly else {
                            ToastCenter.shared.show("此歌曲尚未匹配到可播放音源")
                            return
                        }
                        PlayerService.shared.play(tracks: [track], source: .none, context: .recents)
                    }
                }
            }
        } footer: {
            PlayerClearanceSpacer()
        }
        .navigationTitle("本地收藏夹")
        .musicLibraryNavigationTitle("本地收藏夹", enabled: true)
        .panelRefresh(key: "local-track-favorites") { _ in favorites.reload() }
    }

    private func playDisplayedTracks() {
        guard !playableTracks.isEmpty else {
            ToastCenter.shared.show("没有可播放的本地收藏歌曲")
            return
        }
        if playableTracks.count < displayedTracks.count {
            ToastCenter.shared.show("未匹配音源的歌曲已保留在收藏中，暂不可播放")
        }
        PlayerService.shared.play(tracks: playableTracks, source: .none, context: .recents)
    }
}

private struct LocalFavoriteTrackRow: View {
    let track: Track
    let remove: () -> Void
    let play: () -> Void

    var body: some View {
        Button(action: play) {
            HStack(spacing: Theme.Spacing.control) {
                CachedAsyncImage(url: track.album.picUrl?.resizedImageURL(128)) {
                    Image(systemName: "music.note")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.primary.opacity(0.06))
                }
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(track.name).font(Theme.Typography.body).lineLimit(1)
                    Text(track.artistNames.isEmpty ? "未知歌手" : track.artistNames)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if track.isLocalOnly {
                    Text("待匹配").font(Theme.Typography.caption).foregroundStyle(.secondary)
                } else {
                    Image(systemName: "play.fill").font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
            .padding(.horizontal, Theme.Layout.contentInset)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("从本地收藏中移除", systemImage: "bookmark.slash", role: .destructive, action: remove)
        }
        .accessibilityIdentifier("local-favorite-track-\(track.id)")
    }
}

struct LocalAlbumFavoritesView: View {
    @ObservedObject private var favorites = LocalFavoritesStore.shared

    var body: some View {
        ScenePreservingScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.section) {
                if favorites.albums.isEmpty {
                    EmptyStateView(icon: "square.stack", title: "还没有本地收藏专辑",
                                   subtitle: "在专辑详情页的更多菜单中添加")
                        .frame(maxWidth: .infinity, minHeight: 300)
                } else {
                    CardGrid {
                        ForEach(favorites.albums) { item in
                            NavigationLink(value: Destination.album(item.itemID)) {
                                CoverCardBody(coverURL: item.coverURL?.resizedImageURL(384),
                                              title: item.title,
                                              subtitle: item.subtitle)
                            }
                            .buttonStyle(.cardPress)
                            .contextMenu {
                                Button("从本地收藏中移除", systemImage: "bookmark.slash", role: .destructive) {
                                    favorites.remove(item)
                                }
                            }
                        }
                    }
                }
                PlayerClearanceSpacer()
            }
            .padding(.horizontal, Theme.Layout.contentInset)
            .padding(.top, Theme.Layout.contentInset)
        }
        .navigationTitle("本地收藏专辑")
    }
}
