// SPDX-License-Identifier: GPL-3.0-only
// Adapted from MeloX ArtworkAccentColorProvider.swift and PlaylistDetailContent.swift
// at 9c2f87b57b54ddbab76a4a53736f4840719a0947 (GPL-3.0-only).
// Copyright MeloX contributors. See ThirdPartyNotices/MeloX.md.
import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins
import os

// Keep async results reference-backed and scalar-aligned. SIMD3<Double> in
// the SwiftUI task result triggers a task-allocation abort on device runtimes.
final class DetailArtworkAssets: @unchecked Sendable {
    let palette: DetailArtworkPalette
    let isDark: Bool
    let blurredImage: CGImage?

    init(palette: DetailArtworkPalette, isDark: Bool, blurredImage: CGImage?) {
        self.palette = palette
        self.isDark = isDark
        self.blurredImage = blurredImage
    }

    static func fallback(dark: Bool) -> DetailArtworkAssets {
        DetailArtworkAssets(palette: .fallback(dark: dark), isDark: dark, blurredImage: nil)
    }

    var background: Color { palette.background }
}

struct DetailArtworkPalette: Equatable {
    let background: Color
    let wash: Color
    let elevated: Color
    let accent: Color
    let onBackground: Color
    let onBackgroundVariant: Color
    let divider: Color

    static func make(dominant: DetailArtworkRGB, vibrant: DetailArtworkRGB,
                     edge: DetailArtworkRGB, dark: Bool) -> DetailArtworkPalette {
        let background = dominant.replacing(
            saturation: dark ? 0.20...0.62 : 0.14...0.50,
            lightness: dark ? 0.13 : 0.91
        )
        let wash = edge.replacing(
            saturation: dark ? 0.18...0.58 : 0.12...0.46,
            lightness: dark ? 0.14...0.24 : 0.78...0.90
        )
        let elevated = dominant.replacing(
            saturation: dark ? 0.20...0.62 : 0.14...0.50,
            lightness: dark ? 0.22 : 0.83
        )
        let accent = vibrant.replacing(
            saturation: 0.55...1,
            lightness: dark ? 0.62...0.78 : 0.30...0.44
        )
        let secondary = dominant.replacing(
            saturation: dark ? 0.22...0.50 : 0.22...0.55,
            lightness: dark ? 0.80 : 0.34
        )
        return DetailArtworkPalette(
            background: background,
            wash: wash,
            elevated: elevated,
            accent: accent,
            onBackground: dark ? .white : .black,
            onBackgroundVariant: secondary,
            divider: dark ? .white.opacity(0.12) : .black.opacity(0.10)
        )
    }

    static func fallback(dark: Bool) -> DetailArtworkPalette {
        let neutral = DetailArtworkRGB(red: 0.5, green: 0.5, blue: 0.5)
        return make(dominant: neutral, vibrant: neutral, edge: neutral, dark: dark)
    }
}

private struct DetailArtworkPaletteEnvironmentKey: EnvironmentKey {
    static let defaultValue = DetailArtworkPalette.fallback(dark: false)
}

extension EnvironmentValues {
    var detailArtworkPalette: DetailArtworkPalette {
        get { self[DetailArtworkPaletteEnvironmentKey.self] }
        set { self[DetailArtworkPaletteEnvironmentKey.self] = newValue }
    }
}

struct DetailArtworkRGB: Equatable {
    let red: Double
    let green: Double
    let blue: Double

    fileprivate func replacing(saturation range: ClosedRange<Double>, lightness: Double) -> Color {
        replacing(saturation: range, lightness: lightness...lightness)
    }

    fileprivate func replacing(saturation saturationRange: ClosedRange<Double>,
                               lightness lightnessRange: ClosedRange<Double>) -> Color {
        let hue = hsl.hue
        let sourceSaturation = hsl.saturation
        let saturation = sourceSaturation < 0.12
            ? sourceSaturation
            : min(max(sourceSaturation, saturationRange.lowerBound), saturationRange.upperBound)
        let lightness = min(max(hsl.lightness, lightnessRange.lowerBound), lightnessRange.upperBound)
        let chroma = (1 - abs(2 * lightness - 1)) * saturation
        let section = hue * 6
        let intermediate = chroma * (1 - abs(section.truncatingRemainder(dividingBy: 2) - 1))
        let offset = lightness - chroma / 2
        let channels: (Double, Double, Double)
        switch section {
        case 0..<1: channels = (chroma, intermediate, 0)
        case 1..<2: channels = (intermediate, chroma, 0)
        case 2..<3: channels = (0, chroma, intermediate)
        case 3..<4: channels = (0, intermediate, chroma)
        case 4..<5: channels = (intermediate, 0, chroma)
        default: channels = (chroma, 0, intermediate)
        }
        return Color(red: channels.0 + offset, green: channels.1 + offset, blue: channels.2 + offset)
    }

    fileprivate var hsl: (hue: Double, saturation: Double, lightness: Double) {
        let maximum = max(red, max(green, blue))
        let minimum = min(red, min(green, blue))
        let delta = maximum - minimum
        let lightness = (maximum + minimum) / 2
        guard delta > 0 else { return (0, 0, lightness) }
        let saturation = delta / (1 - abs(2 * lightness - 1))
        var hue: Double
        if maximum == red {
            hue = (green - blue) / delta
        } else if maximum == green {
            hue = (blue - red) / delta + 2
        } else {
            hue = (red - green) / delta + 4
        }
        hue = (hue / 6).truncatingRemainder(dividingBy: 1)
        if hue < 0 { hue += 1 }
        return (hue, saturation, lightness)
    }
}

actor DetailArtworkProvider {
    static let shared = DetailArtworkProvider()
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Coda", category: "DetailArtwork")
    private final class Box: NSObject {
        let assets: DetailArtworkAssets
        init(_ assets: DetailArtworkAssets) { self.assets = assets }
    }
    private final class BlurBox: NSObject {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }
    private nonisolated(unsafe) let cache: NSCache<NSURL, Box> = {
        let cache = NSCache<NSURL, Box>()
        cache.countLimit = 80
        cache.totalCostLimit = 12 * 1_024 * 1_024
        return cache
    }()
    private nonisolated(unsafe) let blurCache: NSCache<NSString, BlurBox> = {
        let cache = NSCache<NSString, BlurBox>()
        cache.countLimit = 60
        cache.totalCostLimit = 16 * 1_024 * 1_024
        return cache
    }()

    private var inflight: [URL: Task<DetailArtworkAssets?, Never>] = [:]

    nonisolated func cachedAssets(for url: URL) -> DetailArtworkAssets? {
        cache.object(forKey: url as NSURL)?.assets
    }

    private nonisolated static func blurCacheKey(url: URL, pixelLimit: Int, radius: Float) -> NSString {
        "\(url.absoluteString)#blur=\(pixelLimit):\(Int((radius * 10).rounded()))" as NSString
    }

    nonisolated func cachedBlurredArtwork(for url: URL, pixelLimit: Int = 256, radius: Float = 16) -> CGImage? {
        blurCache.object(forKey: Self.blurCacheKey(url: url, pixelLimit: pixelLimit, radius: radius))?.image
    }

    private func loadCIImage(for url: URL, pixelLimit: Int) async throws -> CIImage? {
        let resizedURL = url.absoluteString.resizedImageURL(pixelLimit) ?? url
        if let cachedPlatformImage = await ImageCache.shared.image(for: resizedURL),
           let cgImage = cachedPlatformImage.cgImageRef {
            return CIImage(cgImage: cgImage)
        }
        let (data, _) = try await URLSession.shared.data(from: resizedURL.imageSourceURL)
        try Task.checkCancellation()
        return CIImage(data: data, options: [.applyOrientationProperty: true])
    }

    func blurredArtwork(for url: URL, pixelLimit: Int = 256, radius: Float = 16) async -> CGImage? {
        let key = Self.blurCacheKey(url: url, pixelLimit: pixelLimit, radius: radius)
        if let cached = blurCache.object(forKey: key) { return cached.image }
        do {
            guard var image = try await loadCIImage(for: url, pixelLimit: pixelLimit) else { return nil }
            try Task.checkCancellation()
            let limit = CGFloat(pixelLimit)
            let dimension = max(image.extent.width, image.extent.height)
            if dimension > limit {
                let scale = CIFilter.lanczosScaleTransform()
                scale.inputImage = image
                scale.scale = Float(limit / dimension)
                scale.aspectRatio = 1
                image = scale.outputImage ?? image
            }
            let extent = image.extent.integral
            guard extent.width > 0, extent.height > 0 else { return nil }
            let blur = CIFilter.gaussianBlur()
            blur.inputImage = image.clampedToExtent()
            blur.radius = radius
            guard let output = blur.outputImage?.cropped(to: extent),
                  let cgImage = context.createCGImage(output, from: extent, format: .RGBA8, colorSpace: colorSpace)
            else { return nil }
            blurCache.setObject(BlurBox(cgImage), forKey: key, cost: cgImage.width * cgImage.height * 4)
            return cgImage
        } catch {
            return nil
        }
    }

    func assets(for url: URL) async -> DetailArtworkAssets? {
        if let cached = cache.object(forKey: url as NSURL) { return cached.assets }
        if let existing = inflight[url] { return await existing.value }
        let task = Task<DetailArtworkAssets?, Never> {
            await computeAssets(for: url)
        }
        inflight[url] = task
        let result = await task.value
        inflight[url] = nil
        return result
    }

    private func computeAssets(for url: URL) async -> DetailArtworkAssets? {
        let requestURL = url.absoluteString.resizedImageURL(160) ?? url
        guard let platformImage = await ImageCache.shared.image(for: requestURL),
              !Task.isCancelled,
              let cgImage = platformImage.cgImageRef else {
            return nil
        }
        var image = CIImage(cgImage: cgImage)
        let sourceExtent = image.extent
        image = image.transformed(by: CGAffineTransform(
            translationX: -sourceExtent.minX,
            y: -sourceExtent.minY
        ))
        let dimension = max(image.extent.width, image.extent.height)
        if dimension > 160 {
            let scale = CIFilter.lanczosScaleTransform()
            scale.inputImage = image
            scale.scale = Float(160 / dimension)
            scale.aspectRatio = 1
            image = scale.outputImage ?? image
        }
        guard let samples = samplePalette(from: image) else {
            logger.error("Artwork palette extraction could not sample image pixels")
            return nil
        }
        let blur = CIFilter.gaussianBlur()
        blur.inputImage = image.clampedToExtent()
        blur.radius = 18
        let blurred = blur.outputImage.flatMap {
            context.createCGImage($0.cropped(to: image.extent.integral), from: image.extent.integral,
                                  format: .RGBA8, colorSpace: colorSpace)
        }
        let palette = DetailArtworkPalette.make(
            dominant: samples.dominant,
            vibrant: samples.vibrant,
            edge: samples.edge,
            dark: samples.isDark
        )
        let assets = DetailArtworkAssets(palette: palette, isDark: samples.isDark, blurredImage: blurred)
        cache.setObject(Box(assets), forKey: url as NSURL,
                        cost: blurred.map { $0.width * $0.height * 4 } ?? 0)
        return assets
    }

    private func samplePalette(from image: CIImage) -> (
        dominant: DetailArtworkRGB,
        vibrant: DetailArtworkRGB,
        edge: DetailArtworkRGB,
        isDark: Bool
    )? {
        let width = 64
        let height = 64
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        let thumbnail = image
            .transformed(by: CGAffineTransform(
                scaleX: CGFloat(width) / image.extent.width,
                y: CGFloat(height) / image.extent.height
            ))
            .cropped(to: bounds)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        context.render(thumbnail, toBitmap: &pixels, rowBytes: width * 4,
                       bounds: bounds, format: .RGBA8, colorSpace: colorSpace)

        struct Bucket {
            var count = 0
            var red = 0.0
            var green = 0.0
            var blue = 0.0

            var color: DetailArtworkRGB {
                let count = Double(count)
                return DetailArtworkRGB(red: red / count, green: green / count, blue: blue / count)
            }
        }

        var buckets: [Int: Bucket] = [:]
        var edgeRed = 0.0
        var edgeGreen = 0.0
        var edgeBlue = 0.0
        var edgeCount = 0
        var luminance = 0.0
        var pixelCount = 0
        let edgeStart = Int(Double(height) * 0.82)

        for y in 0..<height {
            for x in 0..<width {
                let offset = (y * width + x) * 4
                let alpha = Double(pixels[offset + 3]) / 255
                guard alpha > 0.1 else { continue }
                let red = min(max(Double(pixels[offset]) / 255, 0), 1)
                let green = min(max(Double(pixels[offset + 1]) / 255, 0), 1)
                let blue = min(max(Double(pixels[offset + 2]) / 255, 0), 1)
                let key = (Int(red * 31) << 10) | (Int(green * 31) << 5) | Int(blue * 31)
                var bucket = buckets[key, default: Bucket()]
                bucket.count += 1
                bucket.red += red
                bucket.green += green
                bucket.blue += blue
                buckets[key] = bucket

                luminance += Self.relativeLuminance(red, green, blue)
                pixelCount += 1
                if y >= edgeStart {
                    edgeRed += red
                    edgeGreen += green
                    edgeBlue += blue
                    edgeCount += 1
                }
            }
        }

        guard let dominantBucket = buckets.values.max(by: { $0.count < $1.count }),
              pixelCount > 0, edgeCount > 0 else { return nil }
        let vibrantBucket = buckets.values
            .filter { Self.saturation($0.color) >= 0.12 }
            .max {
                Self.saturation($0.color) * sqrt(Double($0.count))
                    < Self.saturation($1.color) * sqrt(Double($1.count))
            } ?? dominantBucket
        return (
            dominantBucket.color,
            vibrantBucket.color,
            DetailArtworkRGB(red: edgeRed / Double(edgeCount),
                             green: edgeGreen / Double(edgeCount),
                             blue: edgeBlue / Double(edgeCount)),
            luminance / Double(pixelCount) < 0.52
        )
    }

    private static func saturation(_ color: DetailArtworkRGB) -> Double {
        color.hsl.saturation
    }

    private static func relativeLuminance(_ red: Double, _ green: Double, _ blue: Double) -> Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

struct DetailArtworkBackground: ViewModifier {
    let artworkURL: String?
    var enabled = true
    var usesArtworkWash = false
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var assets: DetailArtworkAssets?
    @State private var backgroundID = 0
    @State private var foregroundScheme: ColorScheme?

    private var palette: DetailArtworkAssets {
        if let assets { return assets }
        if let url = artworkURL.flatMap(URL.init(string:)),
           let cached = DetailArtworkProvider.shared.cachedAssets(for: url) {
            return cached
        }
        return .fallback(dark: systemScheme == .dark)
    }

    var phoneLayout = PhonePageLayout()
    private var usesArtworkBackground: Bool {
        enabled && phoneLayout.isEnabled
    }

    private var resolvedForegroundScheme: ColorScheme {
        return foregroundScheme ?? systemScheme
    }

    private func pageColor(_ assets: DetailArtworkAssets) -> Color {
        usesArtworkWash ? assets.palette.wash : assets.background
    }

    func body(content: Content) -> some View {
        content
            .background {
                if usesArtworkBackground {
                    GeometryReader { geometry in
                        ZStack {
                            // Keep the base opaque while complete background layers dissolve.
                            DetailArtworkAssets.fallback(dark: systemScheme == .dark).background
                            artworkLayer(palette, size: geometry.size)
                                .id(backgroundID)
                                // Keep outgoing layers opaque until the incoming layer
                                // covers them, avoiding a gray dip halfway through a dissolve.
                                .transition(reduceMotion ? .identity : .asymmetric(
                                    insertion: .opacity,
                                    removal: .opacity.animation(.linear(duration: 0.001).delay(0.55))))
                                .zIndex(Double(backgroundID))
                        }
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                    }
                    .ignoresSafeArea().accessibilityHidden(true)
                } else {
                    CustomBackgroundPageSurface(fallback: Theme.LikedMusic.background(systemScheme), clearsOnMac: true)
                }
            }
            .preference(key: AppPageBackgroundKey.self,
                        value: usesArtworkBackground ? pageColor(palette) : nil)
            .environment(\.detailArtworkPalette, palette.palette)
            .environment(\.colorScheme, usesArtworkBackground ? resolvedForegroundScheme : systemScheme)
            #if os(iOS)
            .modifier(LegacyBarColorScheme(scheme: usesArtworkBackground ? resolvedForegroundScheme : systemScheme))
            #endif
            .task(id: "\(artworkURL ?? ""):\(usesArtworkBackground)") {
                guard usesArtworkBackground,
                      let url = artworkURL.flatMap(URL.init(string:)) else { return }
                let provider = DetailArtworkProvider.shared
                let cached = provider.cachedAssets(for: url)
                let loaded: DetailArtworkAssets?
                if let cached { loaded = cached }
                else { loaded = await provider.assets(for: url) }
                guard !Task.isCancelled, let loaded else { return }
                // A cache hit on first presentation needs no delayed reveal.
                let duration = assets == nil ? 0.4 : 0.55
                let animation: Animation? = reduceMotion || (assets == nil && cached != nil)
                    // Gentle onset followed by a longer settling phase, without
                    // the pronounced middle acceleration of the standard easeInOut.
                    ? nil : .timingCurve(0.25, 0, 0.2, 1, duration: duration)
                withAnimation(animation) {
                    assets = loaded
                    backgroundID += 1
                }
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    foregroundScheme = loaded.isDark ? .dark : .light
                }
            }
    }

    private func artworkLayer(_ palette: DetailArtworkAssets, size: CGSize) -> some View {
        return ZStack {
            pageColor(palette)
            if let image = palette.blurredImage {
                Image(decorative: image, scale: 1)
                    .resizable().scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .opacity(0.22)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }
}

/// Renders a downscaled, once-baked CoreImage Gaussian blur so hero mirrors and
/// full-screen backdrops never pay a live multi-pass GPU blur on every scroll frame.
struct PreblurredArtworkView: View {
    let artworkURL: String?
    var pixelLimit: Int
    var radius: Float
    @State private var loaded: (key: String, image: CGImage)?

    init(artworkURL: String?, pixelLimit: Int = 256, radius: Float = 16) {
        self.artworkURL = artworkURL
        self.pixelLimit = pixelLimit
        self.radius = radius
    }

    private var url: URL? {
        artworkURL.flatMap { $0.isEmpty ? nil : URL(string: $0) }
    }

    private var requestKey: String {
        "\(artworkURL ?? "")|\(pixelLimit)|\(radius)"
    }

    private var currentImage: CGImage? {
        if let loaded, loaded.key == requestKey { return loaded.image }
        guard let url else { return nil }
        return DetailArtworkProvider.shared.cachedBlurredArtwork(for: url, pixelLimit: pixelLimit, radius: radius)
    }

    var body: some View {
        Group {
            if let cgImage = currentImage {
                Image(decorative: cgImage, scale: 1)
                    .resizable()
            } else {
                Color.clear
            }
        }
        .task(id: requestKey) {
            guard let url else {
                loaded = nil
                return
            }
            let key = requestKey
            if let cached = DetailArtworkProvider.shared.cachedBlurredArtwork(for: url, pixelLimit: pixelLimit, radius: radius) {
                loaded = (key, cached)
                return
            }
            guard let image = await DetailArtworkProvider.shared.blurredArtwork(for: url, pixelLimit: pixelLimit, radius: radius),
                  !Task.isCancelled else { return }
            loaded = (key, image)
        }
    }
}

#if os(iOS)
/// Before iOS 26 the bars follow the artwork's light/dark verdict. From iOS 26
/// on they are Liquid Glass, which picks light or dark from what is actually
/// beneath it; a fixed scheme stops that, and leaves the tab bar at odds with
/// the mini player above it.
private struct LegacyBarColorScheme: ViewModifier {
    let scheme: ColorScheme

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
        } else {
            content.toolbarColorScheme(scheme, for: .navigationBar, .tabBar)
        }
    }
}
#endif
