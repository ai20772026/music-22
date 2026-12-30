import SwiftUI

// CUSTOM: coda18-port

struct AlbumDetailView: View {
    let albumID: Int

    @State private var album: AlbumDetail?
    @State private var tracks: [Track] = []
    @StateObject private var otherAlbumPages = HorizontalPageSource<AlbumSummary>(pageSize: 12)
    @State private var otherAlbumArtistID: Int?
    private var otherAlbums: [AlbumSummary] { otherAlbumPages.items.filter { $0.id != albumID } }
    @State private var isSubscribed = false
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var showFullDescription = false
    @State private var refreshGate = PanelRefreshGate()
    @State private var authentication: String?
    @State private var filter = ""
    @State private var searchFocused = false
    @State private var isSearchPresented = false
    @State private var isSubscribing = false
    #if os(iOS)
    @State private var motionCoverURL: URL?
    @ObservedObject private var settings = SettingsManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #endif
    @ObservedObject private var downloads = DownloadManager.shared

    private let player = PlayerService.shared
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var account: AccountStore
    @ObservedObject private var localFavorites = LocalFavoritesStore.shared
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.replaceDestination) private var replaceDestination

    private var isCompact: Bool { phoneLayout.isEnabled }

    var phoneLayout = PhonePageLayout()
    private var usesPlaylistStyle: Bool { phoneLayout.isEnabled }
    private var usesArtworkHero: Bool {
        #if os(iOS)
        true
        #else
        false
        #endif
    }
    #if os(iOS)
    private var motionCoverEnabled: Bool {
        UIDevice.current.userInterfaceIdiom == .phone && usesPlaylistStyle
            && settings.motionCoverEnabled && settings.detailMotionCoversEnabled && !settings.lowPowerMode && !reduceMotion
    }
    #endif
    private var detailMotionCoverURL: URL? {
        #if os(iOS)
        return motionCoverEnabled ? motionCoverURL : nil
        #else
        return nil
        #endif
    }

    private var displayedTracks: [Track] {
        let query = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        return tracks.filter {
            query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)
                || $0.artistNames.localizedCaseInsensitiveContains(query)
                || $0.album.name.localizedCaseInsensitiveContains(query)
        }
    }

    /// The album's primary artist name, passed down so solo tracks by the album
    /// artist omit the redundant subtitle while collaborations or guest tracks show it.
    private var albumArtistName: String? {
        if let name = album?.artist?.name.trimmingCharacters(in: .whitespacesAndNewlines),
           !name.isEmpty {
            return name
        }
        guard !tracks.isEmpty else { return nil }
        var singleArtistKey: String?
        for track in tracks {
            guard track.artists.count == 1 else { return nil }
            let name = track.artistNames.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            if let existing = singleArtistKey {
                if existing.caseInsensitiveCompare(name) != .orderedSame {
                    return nil
                }
            } else {
                singleArtistKey = name
            }
        }
        return singleArtistKey
    }

    /// Only a collection with songs to show may replace the online page,
    /// otherwise an empty list would hide the error and its retry button.
    private var savedCollectionID: String? {
        let id = "album:\(albumID)"
        return downloads.downloadedSongs(in: id).isEmpty ? nil : id
    }

    var body: some View {
        Group {
            if let savedCollectionID, !downloads.network.connected || errorMessage != nil {
                DownloadedMusicView(collectionID: savedCollectionID)
            } else { onlineContent }
        }
        .panelRefresh(key: "album:\(albumID):\(account.libraryRevision):\(MusicProviderContext.shared.authenticationKey ?? "guest")") { force in
            if downloads.network.connected || savedCollectionID == nil || force { await load(force: force) }
        }
        .phoneCoverFlow(title: album?.name ?? "", tracks: displayedTracks, isLoading: isLoading && errorMessage == nil, cover: album?.picUrl, source: .album(albumID),
                        context: album.map { .album(id: albumID, name: $0.name) })
        #if os(iOS)
        .navigationBarBackButtonHidden(usesPlaylistStyle)
        #endif
        .onAppear {
            RecentCollectionHistory.shared.rememberCover(kind: .album, id: albumID, coverURL: album?.picUrl)
        }
        .onChange(of: album?.picUrl) { cover in
            RecentCollectionHistory.shared.rememberCover(kind: .album, id: albumID, coverURL: cover)
        }
        #if os(iOS)
        .task(id: "\(albumID):\(album?.name ?? ""):\(tracks.first?.id ?? 0):\(motionCoverEnabled)") {
            guard motionCoverEnabled, let album else {
                motionCoverURL = nil
                return
            }
            let artistName = album.artist?.name ?? albumArtistName ?? ""
            if let cached = MotionCoverStore.shared.cached(forAlbumName: album.name, artist: artistName, tracks: tracks) {
                motionCoverURL = cached
                return
            }
            motionCoverURL = nil
            do { try await Task.sleep(for: .milliseconds(600)) } catch { return }
            let url = await MotionCoverStore.shared.video(forAlbumName: album.name, artist: artistName, tracks: tracks)
            guard !Task.isCancelled else { return }
            motionCoverURL = url
        }
        #endif
        .safeAreaInset(edge: .top) {
            PanelRefreshFailure(message: album == nil || savedCollectionID != nil ? nil : errorMessage) {
                Task { await load() }
            }
        }
        .toolbar {
            #if os(iOS)
            if usesPlaylistStyle {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { dismiss() } label: {
                        DetailNavigationGlassIcon(systemName: "chevron.backward")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("返回")
                    .accessibilityIdentifier("albumBack")
                }
            }
            #endif
            if errorMessage != nil, downloads.network.connected, album != nil || savedCollectionID != nil {
                ToolbarItem(placement: .primaryAction) {
                    Button { Task { await load() } } label: { Image(systemName: "arrow.clockwise") }
                        .accessibilityLabel("重试")
                        .help("重试")
                }
            }
        }
    }

    private var otherAlbumLoading: HorizontalPageLoading {
        otherAlbumPages.loading { limit, offset in
            guard let id = otherAlbumArtistID else { return .init(items: [], hasMore: false) }
            let result = try await MusicLibrary.artistAlbums(id: id, limit: limit, offset: offset)
            return .init(items: result.hotAlbums, hasMore: result.more ?? (result.hotAlbums.count == limit))
        }
    }

    private var onlineContent: some View {
        Group {
            if let album {
                SongCollectionSplitPage {
                    albumHeader(album)
                } content: {
                    if !tracks.isEmpty {
                        if displayedTracks.isEmpty && !filter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            EmptyStateView(icon: "magnifyingglass", title: "没有匹配的歌曲",
                                           subtitle: "试试其他歌名、歌手或专辑")
                                .frame(minHeight: 180)
                        } else if !displayedTracks.isEmpty {
                            MusicTrackPanel(tracks: displayedTracks,
                                            scrollsHorizontally: false,
                                            source: .album(albumID),
                                            context: .album(id: albumID, name: album.name),
                                            style: .albumTrack,
                                            showsLikeButton: true,
                                            showsAlbumSubtitle: false,
                                            showsMoreMenu: true,
                                            omittedArtistName: albumArtistName)
                        }
                    }
                    if !otherAlbums.isEmpty {
                        VStack(alignment: .leading, spacing: Theme.Spacing.section) {
                            SectionHeader(title: "该歌手的其他专辑")
                                .padding(.horizontal, Theme.Layout.contentInset)
                                .padding(.top, Theme.Spacing.control)

                            ProfileDetailCoverShelf(itemCount: otherAlbums.count, resetKey: albumID, loading: otherAlbumLoading) { visibleCount in
                                ForEach(otherAlbums.prefix(visibleCount)) { item in
                                    NavigationLink(value: Destination.album(item.id)) {
                                        CoverCardBody(coverURL: item.picUrl?.resizedImageURL(384),
                                                      title: item.name,
                                                      subtitle: Formatters.date(fromMS: item.publishTime))
                                    }
                                    .buttonStyle(.interactiveCard)
                                }
                            }
                        }
                    }
                }
            } else if isLoading {
                SongCollectionSplitPage {
                    loadingHeader
                } content: {
                    MusicLibraryLoadingView(rowsPerColumn: 6, scrollsHorizontally: false)
                }
            } else {
                ScenePreservingScrollView {
                    VStack(alignment: .leading, spacing: Theme.Spacing.section) {
                        if let errorMessage {
                            ErrorStateView(message: errorMessage) { Task { await load() } }
                                .frame(minHeight: 400)
                        }
                        PlayerClearanceSpacer()
                    }
                }
            }
        }
        .loadingCrossfade(album == nil && isLoading)
        .modifier(DetailArtworkBackground(artworkURL: album?.picUrl, usesArtworkWash: true))
        .musicLibraryNavigationTitle(album?.name ?? String(localized: "专辑"), enabled: true)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            if let album {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: toggleAlbumSearch) {
                        DetailNavigationGlassIcon(
                            systemName: isSearchPresented ? "xmark" : "magnifyingglass"
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isSearchPresented ? "关闭搜索" : "搜索专辑歌曲")
                    .accessibilityIdentifier("albumSearchToggle")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        albumMoreMenuItems(album)
                    } label: {
                        DetailNavigationGlassIcon(systemName: "ellipsis")
                    }
                    .buttonStyle(.plain)
                    .preparesPlatforms(of: page(album))
                    .accessibilityLabel("更多操作")
                    .accessibilityIdentifier("albumMoreActions")
                }
            }
        }
        #endif
    }

    private var provider: MusicProvider { account.provider(for: albumID) }

    private var isCollected: Bool {
        guard provider == account.provider else { return AggregateCollections.shared.isCollected(album: albumID) }
        return account.likedAlbums.contains { $0.id == albumID }
    }

    private func refreshCollection(force: Bool) async {
        guard provider == account.provider else { await AggregateCollections.shared.load(provider, force: force); return }
        await account.refreshSublists(force: force)
    }

    private func load(force: Bool = true) async {
        guard !isSubscribing else { return }
        if force { refreshGate.invalidate() }
        let binding = MusicProviderContext.shared.authenticationKey
        if authentication != binding {
            authentication = binding; isSubscribed = false
            otherAlbumPages.replace([], hasMore: false)
            otherAlbumArtistID = nil
        }
        let key = "\(albumID):\(binding ?? "guest"):\(account.libraryRevision):\(downloads.network.connected)"
        guard let ticket = refreshGate.begin(key: key, lifetime: 300, force: force) else { return }
        var success = false
        otherAlbumPages.invalidate()
        isLoading = album == nil
        errorMessage = nil
        defer {
            if refreshGate.isCurrent(ticket) { isLoading = false }
            refreshGate.finish(ticket, success: success)
        }
        do {
            let response = try await MusicLibrary.album(id: albumID)
            guard refreshGate.accepts(ticket), binding == MusicProviderContext.shared.authenticationKey else { return }
            album = response.album
            tracks = response.songs
            isLoading = false
            if provider.supports(.collectionAlbums), account.isLoggedIn(on: provider) {
                // The saved list answers at once; the album's own state, where
                // the platform reports one, wins, and otherwise the list is refreshed.
                isSubscribed = isCollected
                if let dynamic = try? await MusicLibrary.albumDynamic(id: albumID) {
                    guard refreshGate.accepts(ticket), binding == MusicProviderContext.shared.authenticationKey else { return }
                    isSubscribed = dynamic.isSub ?? false
                } else {
                    await refreshCollection(force: force)
                    guard refreshGate.accepts(ticket), binding == MusicProviderContext.shared.authenticationKey else { return }
                    isSubscribed = isCollected
                }
            }
            isLoading = false
            if let artistID = response.album.artist?.id,
               let albums = try? await MusicLibrary.artistAlbums(id: artistID, limit: 12) {
                guard refreshGate.accepts(ticket), binding == MusicProviderContext.shared.authenticationKey else { return }
                otherAlbumArtistID = artistID
                otherAlbumPages.replace(albums.hotAlbums, hasMore: albums.more ?? (albums.hotAlbums.count == 12))
            }
            success = refreshGate.accepts(ticket) && binding == MusicProviderContext.shared.authenticationKey
        } catch {
            guard refreshGate.accepts(ticket), binding == MusicProviderContext.shared.authenticationKey else { return }
            errorMessage = error.localizedDescription
        }
    }

    private func page(_ album: AlbumDetail) -> PlatformPage {
        .album(album, id: albumID, tracks: tracks, provider: provider)
    }

    @ViewBuilder
    private func albumHeader(_ album: AlbumDetail) -> some View {
        if usesArtworkHero {
            VStack(spacing: Theme.Spacing.component) {
                DetailArtworkHero(
                    artworkURL: album.picUrl,
                    motionCoverURL: detailMotionCoverURL,
                    usesArtworkWash: true,
                    artworkPixelSize: 1536,
                    bottomFadeHeight: 112
                ) { palette, colorScheme in
                    VStack(spacing: 4) {
                        Text(album.name)
                            .font(.system(size: 36, weight: .bold))
                            .lineLimit(2)
                            .minimumScaleFactor(0.72)
                            .shadow(color: colorScheme == .dark ? .black.opacity(0.30) : .white.opacity(0.20),
                                    radius: 12, y: 2)
                            .accessibilityAddTraits(.isHeader)
                        Text(album.artist?.name ?? String(localized: "专辑"))
                            .font(.subheadline)
                            .lineLimit(1)
                            .foregroundStyle(palette.onBackgroundVariant)
                        Text(albumMetadata(album))
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(palette.onBackgroundVariant)
                    }
                    .foregroundStyle(palette.onBackground)
                }
                .multilineTextAlignment(.center)
                .animation(.easeInOut(duration: 0.4), value: detailMotionCoverURL)

                if isSearchPresented {
                    PlaylistSearchBar(
                        text: $filter,
                        isFocused: $searchFocused,
                        placeholder: String(localized: "在专辑中搜索")
                    )
                    .padding(.horizontal, phoneLayout.contentInset)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                albumActionRow(album)
            }
            .sheet(isPresented: $showFullDescription) {
                albumDescriptionSheet(album)
            }
        } else {
            PlaylistHeader(
                artworkURL: album.picUrl, title: album.name,
                subtitle: album.artist?.name ?? String(localized: "专辑"),
                subtitleDestination: album.artist.map { .artist($0.id) },
                avatarURL: album.artist?.picUrl,
                metadataText: albumMetadata(album),
                filter: $filter, searchFocused: $searchFocused,
                searchPlaceholder: String(localized: "在专辑中搜索"),
                showsInlineSearch: true
            ) {
                let canCloudSave = provider.supports(.collectionAlbums) && account.isLoggedIn(on: provider)
                let isSavedState = isSubscribed || localFavorites.isSaved(kind: .album, id: albumID)
                PlaylistPrimaryActions(
                    isSaved: isSavedState, canSave: !isLoading,
                    canPlay: !displayedTracks.isEmpty, isSaving: isSubscribing,
                    onToggleSaved: toggleSubscribe,
                    onPlayAll: {
                        player.play(tracks: displayedTracks, source: .album(albumID),
                                    context: .album(id: albumID, name: album.name))
                        RecentCollectionHistory.shared.updateCover(kind: .album, id: albumID, coverURL: album.picUrl)
                    },
                    onShufflePlay: {
                        player.playShuffled(tracks: displayedTracks, source: .album(albumID),
                                            context: .album(id: albumID, name: album.name))
                        RecentCollectionHistory.shared.updateCover(kind: .album, id: albumID, coverURL: album.picUrl)
                    },
                    showsSaveInTrailingSlot: true,
                    saveAccessibilityLabel: isSavedState ? String(localized: "取消收藏专辑") : (canCloudSave ? String(localized: "收藏专辑") : String(localized: "本地收藏专辑")),
                    saveAccessibilityIdentifier: "albumSubscribe"
                ) {
                    Menu {
                        albumMoreMenuItems(album)
                    } label: { PlaylistMoreLabel() }
                    .tint(.primary)
                    .preparesPlatforms(of: page(album))
                    .accessibilityLabel("更多操作")
                    .accessibilityIdentifier("albumMoreActions")
                }
            }
            .sheet(isPresented: $showFullDescription) {
                albumDescriptionSheet(album)
            }
        }
    }

    private func albumDescriptionSheet(_ album: AlbumDetail) -> some View {
        NavigationStack {
            ScenePreservingScrollView {
                Text(album.description ?? "").padding(Theme.Spacing.phonePage)
            }
            .navigationTitle("专辑简介")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { showFullDescription = false }
                }
            }
        }
    }

    private func albumMetadata(_ album: AlbumDetail) -> String {
        let trackSummary = "\(tracks.count) 首歌曲 · \(totalDuration)"
        guard album.publishTime > 0 else { return trackSummary }
        return "\(trackSummary) · \(Formatters.date(fromMS: album.publishTime))"
    }

    private func albumActionRow(_ album: AlbumDetail) -> some View {
        let isSavedState = isSubscribed || localFavorites.isSaved(kind: .album, id: albumID)
        let canCloudSave = provider.supports(.collectionAlbums) && account.isLoggedIn(on: provider)

        return HStack(spacing: Theme.Spacing.small) {
            Button {
                player.playShuffled(tracks: displayedTracks, source: .album(albumID),
                                    context: .album(id: albumID, name: album.name))
                RecentCollectionHistory.shared.updateCover(kind: .album, id: albumID, coverURL: album.picUrl)
            } label: {
                albumActionIcon("shuffle")
            }
            .disabled(displayedTracks.isEmpty)
            .accessibilityLabel("随机播放专辑")
            .accessibilityIdentifier("albumShuffle")

            Button {
                player.play(tracks: displayedTracks, source: .album(albumID),
                            context: .album(id: albumID, name: album.name))
                RecentCollectionHistory.shared.updateCover(kind: .album, id: albumID, coverURL: album.picUrl)
            } label: {
                Label("播放", systemImage: "play.fill")
                    .font(Theme.Typography.cardTitle)
                    .frame(minWidth: 100, maxWidth: .infinity)
                    .frame(height: 52)
                    .foregroundStyle(.black)
                    .background(.white, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(displayedTracks.isEmpty)
            .accessibilityIdentifier("albumPlay")

            Button(action: toggleSubscribe) {
                CollectionStarIcon(isSelected: isSavedState)
                    .font(.title2.weight(.semibold))
                    .frame(width: 52, height: 52)
                    .compatGlass(interactive: true, in: Circle())
                    .overlay(Circle().stroke(.primary.opacity(0.12), lineWidth: 1))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(isLoading || isSubscribing)
            .accessibilityLabel(isSavedState ? String(localized: "取消收藏专辑")
                : (canCloudSave ? String(localized: "收藏专辑") : String(localized: "本地收藏专辑")))
            .accessibilityIdentifier("albumSubscribe")
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 380)
        .padding(.horizontal, phoneLayout.contentInset)
    }

    private func albumActionIcon(_ systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.title2.weight(.semibold))
            .frame(width: 52, height: 52)
            .compatGlass(interactive: true, in: Circle())
            .overlay(Circle().stroke(.primary.opacity(0.12), lineWidth: 1))
            .contentShape(Circle())
    }

    private func toggleAlbumSearch() {
        withAnimation(.easeInOut(duration: 0.2)) {
            isSearchPresented.toggle()
            searchFocused = isSearchPresented
            if !isSearchPresented {
                filter = ""
            }
        }
    }

    @ViewBuilder
    private func albumMoreMenuItems(_ album: AlbumDetail) -> some View {
        if let artist = album.artist {
            NavigationLink(value: Destination.artist(artist.id)) {
                Label("查看歌手", systemImage: "person.fill")
            }
        }
        if let description = album.description, !description.isEmpty {
            Button { showFullDescription = true } label: {
                Label("专辑简介", systemImage: "text.alignleft")
            }
        }
        PlatformPageMenu(page: page(album), replace: replaceDestination)
        DownloadCollectionButton(tracks: tracks, owner: "album:\(albumID)",
                                 name: album.name, menuPresentation: true)
    }

    private var totalDuration: String {
        let totalMS = tracks.reduce(into: 0) { $0 += $1.durationMS }
        return Formatters.longDuration(TimeInterval(totalMS) / 1000)
    }

    private func toggleSubscribe() {
        guard !isSubscribing else { return }
        let canCloudSave = provider.supports(.collectionAlbums) && account.isLoggedIn(on: provider)
        if !canCloudSave {
            guard let album else { return }
            let nowSaved = localFavorites.toggle(
                kind: .album,
                id: albumID,
                provider: provider,
                title: album.name,
                subtitle: album.artist?.name ?? provider.name,
                coverURL: album.picUrl,
                trackCount: tracks.count
            )
            ToastCenter.shared.show(nowSaved ? String(localized: "已本地收藏专辑（可在音乐库查看）") : String(localized: "已取消本地收藏"))
            return
        }
        refreshGate.invalidate()
        isSubscribing = true
        let binding = MusicProviderContext.shared.authenticationKey
        let target = !isSubscribed
        isSubscribed = target
        Task {
            defer { isSubscribing = false }
            do {
                try await MusicLibrary.subscribeAlbum(id: albumID, subscribe: target)
                guard binding == MusicProviderContext.shared.authenticationKey else { return }
                ToastCenter.shared.show(isSubscribed ? String(localized: "已收藏专辑") : String(localized: "已取消收藏"))
                await refreshCollection(force: true)
            } catch {
                guard binding == MusicProviderContext.shared.authenticationKey else { return }
                isSubscribed = !target
                ToastCenter.shared.show(error.localizedDescription)
            }
        }
    }

    private var loadingHeader: some View {
        MusicLibraryHeaderSkeleton()
    }
}
