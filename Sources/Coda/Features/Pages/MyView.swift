import SwiftUI

// CUSTOM: coda17-port
import UniformTypeIdentifiers
#if os(iOS)
import PhotosUI
import UIKit
#endif

// CUSTOM: coda02-port — My tab UI; uses coda-17 account, local-favorites, and navigation services.
struct MyView: View {
    @AppStorage("localProfile.name") private var localName = "本地账号"
    @AppStorage("localProfile.signature") private var localSignature = ""
    @AppStorage("localProfile.avatar") private var localAvatar = "person.crop.circle.fill"
    @AppStorage("localProfile.avatarPhoto") private var localAvatarPhoto = Data()
    @AppStorage("localProfile.pageArtworkData") private var localPageArtworkData = Data()
    @AppStorage("localProfile.pageArtworkEnabled") private var isLocalPageArtworkEnabled = false
    @AppStorage("localProfile.pageArtworkAccentHex") private var localPageArtworkAccentHex = ""
    @AppStorage(Theme.pageBackgroundEnabledKey) private var pageBackgroundEnabled = false
    @AppStorage(Theme.pageBackgroundColorHexKey) private var pageBackgroundColorHex = "EC4949"
    @ObservedObject private var account = AccountStore.shared
    @ObservedObject private var accounts = MusicAccountManager.shared
    @ObservedObject private var aggregate = AggregateMode.shared
    @ObservedObject private var favorites = LocalFavoritesStore.shared
    @ObservedObject private var trackFavorites = LocalTrackFavoritesStore.shared
    @Environment(\.openDestination) private var openDestination
    @State private var showsProfileEditor = false
    @State private var showsAccountManager = false
    @State private var isExporting = false
    @State private var exportDocument: FavoritesTextDocument?
    @State private var pageArtworkTopInset: CGFloat?
    #if os(iOS)
    @StateObject private var lxmcFilePicker = FilePicker()
    @State private var isImportingLXMC = false
    #endif
    @StateObject private var accountsPresentation = MusicAccountsPresentation()
    private var phoneLayout = PhonePageLayout()

    private var signedInAccounts: [MusicAccount] {
        let providers = Set(accounts.accounts.map(\.provider))
        let orderedProviders = MusicProvider.allCases.filter { providers.contains($0) }
        return orderedProviders.compactMap { provider in
            let candidates = accounts.accounts.filter { $0.provider == provider }
            return candidates.first(where: { aggregate.isUsing($0) }) ?? candidates.first
        }
    }

    var body: some View {
        let pageArtwork = isLocalPageArtworkEnabled ? localPageArtwork : nil
        GeometryReader { geometry in
            let contentTop = geometry.frame(in: .global).minY
            let artworkTopInset = pageArtworkTopInset ?? max(0, contentTop)
            let artworkHeight = pageArtwork.map { geometry.size.width / $0.aspectRatio } ?? 0
            ScenePreservingScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.section) {
                    if let pageArtwork {
                        localPageArtworkHeader(image: pageArtwork.image, height: artworkHeight + artworkTopInset)
                            .padding(.horizontal, -phoneLayout.contentInset)
                            .offset(y: -artworkTopInset)
                            .padding(.bottom, -artworkTopInset)
                    }
                    profileCard
                    accountSection
                    libraryActions
                    PlayerClearanceSpacer()
                }
                .padding(.horizontal, phoneLayout.contentInset)
                .pageHeaderTopPadding(0)
            }
            .onAppear {
                pageArtworkTopInset = max(0, geometry.frame(in: .global).minY)
                migratePageArtworkTheme()
            }
            .onChange(of: geometry.size) { _ in
                pageArtworkTopInset = max(0, geometry.frame(in: .global).minY)
            }
        }
        .sheet(isPresented: $showsProfileEditor) {
            LocalProfileEditor(name: $localName, signature: $localSignature,
                               avatar: $localAvatar, avatarPhoto: $localAvatarPhoto,
                               pageArtworkData: $localPageArtworkData,
                               pageArtworkEnabled: $isLocalPageArtworkEnabled,
                               pageArtworkAccentHex: $localPageArtworkAccentHex,
                               pageBackgroundEnabled: $pageBackgroundEnabled,
                               pageBackgroundColorHex: $pageBackgroundColorHex)
        }
        .sheet(isPresented: $showsAccountManager) {
            NavigationStack {
                Form {
                    MusicAccountsSection(presentation: accountsPresentation)
                }
                .navigationTitle("账号管理")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { showsAccountManager = false }
                    }
                }
            }
            // CUSTOM: coda02-port — use clear navigation chrome in the account-management sheet while retaining its title and Done action.
            .appNavigationBarBackground()
            .modifier(MusicAccountsPresenter(presentation: accountsPresentation))
        }
        #if os(iOS)
        .filePickerHost(lxmcFilePicker)
        #endif
        .fileExporter(isPresented: $isExporting, document: exportDocument, contentType: .plainText,
                      defaultFilename: "Coda-本地收藏") { result in
            switch result {
            case .success:
                ToastCenter.shared.show("本地收藏已导出")
            case .failure(let error):
                ToastCenter.shared.show("导出本地收藏失败：\(error.localizedDescription)")
            }
        }
        .task(id: account.sessionRevision) {
            do {
                try accounts.rememberCurrent()
                await accounts.refreshMemberships()
            } catch {
                ToastCenter.shared.show("保存账号信息失败：\(error.localizedDescription)")
            }
        }
    }

    private var profileCard: some View {
        Button {
            showsProfileEditor = true
        } label: {
            HStack(spacing: Theme.Spacing.component) {
                LocalProfileAvatar(data: localAvatarPhoto, symbol: localAvatar, size: 68)
                VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                    Text(localName.isEmpty ? "本地账号" : localName)
                        .font(Theme.Typography.detailTitle)
                        .lineLimit(1)
                    Text(localSignature.isEmpty ? "添加个性签名" : localSignature)
                        .font(Theme.Typography.secondary)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(Theme.Spacing.component)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("localProfileCard")
    }

    private var accountSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.control) {
            HStack {
                Text("已登录的平台")
                    .font(Theme.Typography.sectionTitle)
                Spacer()
                Button("管理") { showsAccountManager = true }
                    .font(Theme.Typography.secondary.weight(.medium)).buttonStyle(.plain)
            }

            if signedInAccounts.isEmpty {
                Text("尚未登录音乐平台账号")
                    .font(Theme.Typography.secondary)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, Theme.Spacing.small)
            } else {
                ForEach(signedInAccounts, id: \.id) { item in
                    Button {
                        Task { await toggle(item) }
                    } label: {
                        SwitcherCard(identity: AccountCardIdentity(item), isOn: aggregate.isUsing(item))
                    }
                    .buttonStyle(SwitcherCardButtonStyle())
                    .disabled(accounts.isSwitching)
                    .accessibilityIdentifier("my-account-\(item.id)")
                }
            }
        }
        .padding(Theme.Spacing.component)
        // CUSTOM: coda02-port — use the reference's light account card surface.
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
    }

    private var libraryActions: some View {
        // CUSTOM: coda02-port — keep the actions in Coda-02's single unheaded card.
        VStack(spacing: 0) {
            actionRow("本地收藏", icon: "bookmark", destination: .localFavorites)
            actionRow("本地收藏专辑", icon: "square.stack", destination: .localAlbumFavorites)
            actionRow("下载", icon: "arrow.down.circle", destination: .downloaded)
            actionRow("最近播放", icon: "clock", destination: .recents)
            #if os(iOS)
            Button(action: beginLXMCImport) {
                HStack(spacing: Theme.Spacing.control) {
                    if isImportingLXMC { ProgressView() }
                    Label(isImportingLXMC ? "正在导入洛雪歌单" : "导入洛雪歌单到本地收藏",
                          systemImage: "square.and.arrow.down")
                }
                .font(Theme.Typography.body)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isImportingLXMC)
            .accessibilityIdentifier("importLXMCPlaylist")
            #endif
            Button {
                exportDocument = FavoritesTextDocument(text: favoritesExportText)
                isExporting = true
            } label: {
                Label("导出本地收藏", systemImage: "square.and.arrow.up")
                    .font(Theme.Typography.body)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(trackFavorites.tracks.isEmpty && !favorites.items.contains(where: { $0.kind == .album }))
            Button {
                openDestination(.sidebar(.settings))
            } label: {
                Label("设置", systemImage: "gearshape")
                    .font(Theme.Typography.body)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, Theme.Spacing.component)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
    }

    private var favoritesExportText: String {
        let songs = trackFavorites.tracks.map { "\($0.name)\t\($0.artistNames)" }
        let albums = favorites.items.filter { $0.kind == .album }.map { "\($0.title)\t\($0.subtitle)" }
        return (["本地收藏歌曲", "歌名\t作者"] + songs + ["", "本地收藏专辑", "专辑\t作者"] + albums)
            .joined(separator: "\n")
    }

    private var localPageArtwork: (image: Image, aspectRatio: CGFloat)? {
        guard let image = PlatformImage(data: localPageArtworkData),
              image.size.width > 0, image.size.height > 0 else { return nil }
        return (Image(platformImage: image), image.size.width / image.size.height)
    }

    private func localPageArtworkHeader(image: Image, height: CGFloat) -> some View {
        GeometryReader { geometry in
            image.resizable().scaledToFill()
                .frame(width: geometry.size.width, height: height)
                .clipped()
                .mask {
                    LinearGradient(stops: [
                        .init(color: .black, location: 0),
                        .init(color: .black, location: 0.72),
                        .init(color: .clear, location: 1),
                    ], startPoint: .top, endPoint: .bottom)
                }
        }
        .frame(height: height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @MainActor
    private func migratePageArtworkTheme() {
        guard !localPageArtworkData.isEmpty,
              UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?[Theme.pageBackgroundEnabledKey] == nil
        else { return }
        if let image = PlatformImage(data: localPageArtworkData) {
            let accent = localPageArtworkAccentHex.isEmpty
                ? Theme.hex(from: ArtworkPalette.extract(from: image, cacheKey: "local-profile-page-migration").primary)
                : localPageArtworkAccentHex
            localPageArtworkAccentHex = accent
            pageBackgroundColorHex = accent
        }
        pageBackgroundEnabled = true
    }

    #if os(iOS)
    // CUSTOM: coda02-port — expose picker progress and cancellation feedback for LXMC imports.
    private func beginLXMCImport() {
        guard !isImportingLXMC else { return }
        isImportingLXMC = true
        lxmcFilePicker.present([.lxmc, .json, .data], asCopy: true) { result in
            isImportingLXMC = false
            switch result {
            case .success(let urls):
                guard let url = urls.first else {
                    ToastCenter.shared.show("未选择洛雪歌单文件")
                    return
                }
                Task { await importLXMC(from: url) }
            case .failure(let error):
                if (error as? CocoaError)?.code != .userCancelled {
                    ToastCenter.shared.show("打开文件失败：\(error.localizedDescription)")
                }
            }
        }
    }

    @MainActor
    private func importLXMC(from url: URL) async {
        guard !isImportingLXMC else { return }
        isImportingLXMC = true
        defer { isImportingLXMC = false }
        let hasSecurityScope = url.startAccessingSecurityScopedResource()
        defer { if hasSecurityScope { url.stopAccessingSecurityScopedResource() } }

        do {
            let contents = try LXMCPlaylistArchive.decodeContents(fileAt: url)
            let summary = try LXMCPlaylistImporter.addToLocalFavorites(contents.tracks, store: trackFavorites) { completed, total in
                if completed == total || completed.isMultiple(of: 10) {
                    ToastCenter.shared.show("正在导入歌曲：\(completed)/\(total)")
                }
            }
            ToastCenter.shared.show("导入完成：\(summary.imported) 首已加入本地收藏，\(summary.localOnly) 首待匹配音源，\(summary.skippedIncomplete) 首信息不完整已跳过")
        } catch {
            ToastCenter.shared.show("导入失败：\(error.localizedDescription)")
        }
    }
    #endif

    private func actionRow(_ title: LocalizedStringKey, icon: String, destination: Destination) -> some View {
        NavigationLink(value: destination) {
            Label(title, systemImage: icon)
                .font(Theme.Typography.body)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @MainActor
    private func toggle(_ item: MusicAccount) async {
        do {
            try await aggregate.toggle(item)
        } catch {
            ToastCenter.shared.show("切换账号失败：\(error.localizedDescription)")
        }
    }
}

private struct FavoritesTextDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }
    let text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              let value = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        text = value
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

private struct LocalProfileAvatar: View {
    let data: Data
    let symbol: String
    let size: CGFloat

    var body: some View {
        Group {
            if let image = PlatformImage(data: data) {
                Image(platformImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: symbol)
                    .resizable()
                    .scaledToFit()
                    .padding(size * 0.22)
                    .foregroundStyle(Theme.accent)
                    .background(Theme.accent.opacity(0.12))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(.white.opacity(0.65), lineWidth: 1))
    }
}

private struct LocalProfileEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var name: String
    @Binding var signature: String
    @Binding var avatar: String
    @Binding var avatarPhoto: Data
    @Binding var pageArtworkData: Data
    @Binding var pageArtworkEnabled: Bool
    @Binding var pageArtworkAccentHex: String
    @Binding var pageBackgroundEnabled: Bool
    @Binding var pageBackgroundColorHex: String
    #if os(iOS)
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var selectedPageArtwork: PhotosPickerItem?
    #endif

    private let avatarOptions = [
        "person.crop.circle.fill", "person.fill", "face.smiling.fill", "music.note",
        "headphones", "sparkles", "cat.fill", "pawprint.fill",
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("头像") {
                    LocalProfileAvatar(data: avatarPhoto, symbol: avatar, size: 72)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Theme.Spacing.small)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 56))], spacing: Theme.Spacing.control) {
                        ForEach(avatarOptions, id: \.self) { option in
                            Button {
                                avatar = option
                                avatarPhoto = Data()
                            } label: {
                                Image(systemName: option)
                                    .font(.system(size: 24))
                                    .foregroundStyle(avatarPhoto.isEmpty && avatar == option ? Theme.accent : .secondary)
                                    .frame(width: 52, height: 52)
                                    .background(Theme.accent.opacity(avatarPhoto.isEmpty && avatar == option ? 0.12 : 0.04),
                                                in: Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(avatarPhoto.isEmpty && avatar == option ? .isSelected : [])
                        }
                    }
                    #if os(iOS)
                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        Label("从相册选择照片", systemImage: "photo")
                    }
                    if !avatarPhoto.isEmpty {
                        Button("移除照片", role: .destructive) { avatarPhoto = Data() }
                    }
                    #endif
                }
                Section("名称") {
                    TextField("本地账号", text: $name)
                }
                Section("个性签名") {
                    TextField("添加个性签名", text: $signature, axis: .vertical)
                        .lineLimit(2...4)
                }
                #if os(iOS)
                Section("页面照片") {
                    Toggle("显示页面照片背景", isOn: $pageArtworkEnabled)
                        .disabled(pageArtworkData.isEmpty)
                        .accessibilityIdentifier("localPageArtworkToggle")
                        .onChange(of: pageArtworkEnabled) { enabled in
                            guard enabled, !pageArtworkData.isEmpty else { return }
                            if !pageArtworkAccentHex.isEmpty { pageBackgroundColorHex = pageArtworkAccentHex }
                            pageBackgroundEnabled = true
                        }
                    PhotosPicker(selection: $selectedPageArtwork, matching: .images) {
                        Label(pageArtworkData.isEmpty ? "选择页面照片" : "更换页面照片", systemImage: "photo")
                    }
                    .accessibilityIdentifier("selectLocalPageArtwork")
                    if !pageArtworkData.isEmpty {
                        Button("移除页面照片", systemImage: "trash", role: .destructive) {
                            pageArtworkEnabled = false
                            pageArtworkData = Data()
                            pageArtworkAccentHex = ""
                            pageBackgroundEnabled = false
                            pageBackgroundColorHex = "EC4949"
                        }
                        .accessibilityIdentifier("removeLocalPageArtwork")
                    }
                }
                #endif
            }
            .navigationTitle("编辑本地账号")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            #if os(iOS)
            .onChange(of: selectedPhoto) { item in
                guard let item else { return }
                Task { await importPhoto(item) }
            }
            .onChange(of: selectedPageArtwork) { item in
                guard let item else { return }
                Task { await importPageArtwork(item) }
            }
            #endif
        }
        // CUSTOM: coda02-port — use clear navigation chrome in the profile editor sheet.
        .appNavigationBarBackground()
    }

    #if os(iOS)
    @MainActor
    private func importPhoto(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data),
                  let thumbnail = Self.thumbnailData(image) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            avatarPhoto = thumbnail
            selectedPhoto = nil
        } catch {
            ToastCenter.shared.show("导入头像失败：\(error.localizedDescription)")
        }
    }

    @MainActor
    private func importPageArtwork(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data),
                  let optimized = Self.optimizedPageArtworkData(image) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let palette = ArtworkPalette.extract(from: image, cacheKey: "local-profile-page-\(UUID().uuidString)")
            pageArtworkData = optimized
            let accent = Theme.hex(from: palette.primary)
            pageArtworkAccentHex = accent
            pageBackgroundColorHex = accent
            pageArtworkEnabled = true
            pageBackgroundEnabled = true
            selectedPageArtwork = nil
        } catch {
            ToastCenter.shared.show("导入页面照片失败：\(error.localizedDescription)")
        }
    }

    private static func thumbnailData(_ image: UIImage) -> Data? {
        let side: CGFloat = 512
        guard image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = max(side / image.size.width, side / image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let rect = CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height)
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
            .image { _ in image.draw(in: rect) }
            .jpegData(compressionQuality: 0.82)
    }

    private static func optimizedPageArtworkData(_ image: UIImage) -> Data? {
        let maximumSide: CGFloat = 1800
        guard image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = min(1, maximumSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format)
            .image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
            .jpegData(compressionQuality: 0.88)
    }
    #endif
}
