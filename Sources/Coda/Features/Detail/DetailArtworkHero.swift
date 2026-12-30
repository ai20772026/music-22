import SwiftUI

#if os(iOS)
import UIKit
#endif

/// Edge-to-edge artwork hero that dissolves its foot into the detail page color.
struct DetailArtworkHero<Content: View>: View {
    let artworkURL: String?
    var motionCoverURL: URL? = nil
    var usesArtworkWash = false
    var artworkPixelSize = 2048
    var bottomFadeHeight: CGFloat = 0
    @ViewBuilder var content: (DetailArtworkPalette, ColorScheme) -> Content

    @Environment(\.detailArtworkPalette) private var artworkPalette
    @Environment(\.colorScheme) private var colorScheme
    #if os(iOS)
    @State private var motionVideoReady = false
    @State private var heroOnScreen = true
    @State private var nowPlayingPresented = PlayerService.shared.showNowPlaying
    #endif

    private var pageColor: Color {
        usesArtworkWash ? artworkPalette.wash : artworkPalette.background
    }

    private var topBleed: CGFloat {
        #if os(iOS)
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
        let fallback: CGFloat = UIDevice.current.userInterfaceIdiom == .phone ? 59 : 24
        return max(window?.safeAreaInsets.top ?? fallback, fallback) + 44
        #else
        0
        #endif
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .top) {
                pageColor
                bleedLayer(
                    CachedAsyncImage(url: artworkURL?.resizedImageURL(artworkPixelSize), animated: false) {
                        Theme.LikedMusic.cover
                    },
                    size: size
                )
                #if os(iOS)
                if let motionCoverURL {
                    let playingMotion = heroOnScreen && !nowPlayingPresented
                        && geometry.frame(in: .global).maxY > 0
                    bleedLayer(
                        LoopingVideo(url: motionCoverURL, playing: playingMotion) {
                            motionVideoReady = true
                        }
                        .id(motionCoverURL)
                        .opacity(motionVideoReady ? 1 : 0)
                        .animation(.easeInOut(duration: 0.35), value: motionVideoReady)
                        .allowsHitTesting(false),
                        size: size
                    )
                }
                #endif
                if motionCoverURL == nil {
                    bleedLayer(
                        CachedAsyncImage(url: artworkURL?.resizedImageURL(artworkPixelSize), animated: false) {
                            Theme.LikedMusic.cover
                        }
                        .blur(radius: 48)
                        .mask {
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: 0.55),
                                    .init(color: .white, location: 0.85)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        },
                        size: size
                    )
                }
                bleedLayer(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.45),
                            .init(color: pageColor.opacity(0.30), location: 0.65),
                            .init(color: pageColor.opacity(0.72), location: 0.82),
                            .init(color: pageColor.opacity(0.95), location: 0.94),
                            .init(color: pageColor, location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    size: size
                )
            }
            .frame(width: size.width, height: size.height)
            .overlay(alignment: .bottom) {
                content(artworkPalette, colorScheme)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, Theme.Spacing.phonePage)
                    .padding(.bottom, Theme.Spacing.page)
            }
            .animation(.easeInOut(duration: 0.4), value: artworkPalette)
        }
        .overlay(alignment: .bottom) {
            if bottomFadeHeight > 0 {
                LinearGradient(
                    colors: [pageColor, .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: bottomFadeHeight)
                .offset(y: bottomFadeHeight)
                .allowsHitTesting(false)
            }
        }
        .aspectRatio(0.95, contentMode: .fit)
        .frame(maxHeight: 520)
        #if os(iOS)
        .onAppear { heroOnScreen = true }
        .onDisappear { heroOnScreen = false }
        .onChange(of: motionCoverURL) { _ in motionVideoReady = false }
        .onReceive(PlayerService.shared.$showNowPlaying) { nowPlayingPresented = $0 }
        #endif
    }

    private func bleedLayer<Layer: View>(_ layer: Layer, size: CGSize) -> some View {
        layer
            .frame(width: size.width, height: size.height + topBleed)
            .clipped()
            .offset(y: -topBleed)
            .frame(width: size.width, height: size.height, alignment: .top)
    }
}
