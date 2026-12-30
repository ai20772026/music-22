// CUSTOM: coda02-port - provider recommendation cards are built only from registered
// capabilities and data returned by the active platform/plugin.
import Foundation

// CUSTOM: coda18-port

enum ProviderRecommendationCatalog {
    static func otherModeNames(for provider: MusicProvider) -> [String] {
        switch provider.rawValue {
        case "netease":
            return ["元气通勤", "运动健身", "深夜治愈", "学习专注", "放松冥想", "开车兜风", "做家务", "咖啡馆", "散步漫游"]
        case "qq":
            return ["流行", "摇滚", "电子", "民谣", "说唱", "古典", "华语", "欧美", "日韩", "轻音乐", "爵士", "乡村", "R&B", "嘻哈",
                    "通勤", "运动", "睡眠", "学习", "开车", "放松", "聚会", "跑步", "健身", "治愈", "怀旧", "咖啡馆",
                    "散步", "自习室", "派对", "晚安", "清晨", "工作", "做家务", "旅行", "驾驶", "城市漫游"]
        case "kugou":
            return ["运动", "睡眠", "学习", "通勤", "开车", "放松", "聚会", "怀旧", "治愈", "古风", "DJ舞曲",
                    "流行", "摇滚", "电子", "民谣", "说唱", "古典", "K-pop", "J-pop"]
        case "qishui":
            return ["运动", "睡眠", "学习", "通勤", "开车", "放松", "治愈", "怀旧", "说唱", "摇滚", "电子", "民谣",
                    "流行", "华语", "欧美", "古风", "爵士", "轻音乐", "咖啡馆", "散步", "做家务", "聚会"]
        case "kuwo":
            return ["流行", "摇滚", "电子", "民谣", "说唱", "古典", "华语", "欧美", "日韩", "爵士", "轻音乐", "古风",
                    "通勤", "运动", "睡眠", "学习", "开车", "放松", "聚会", "治愈", "怀旧", "情绪",
                    "开心", "伤感", "轻松", "浪漫", "励志", "晚安", "清晨", "咖啡馆", "City Walk", "特色模式",
                    "跑步", "健身", "工作", "散步", "旅行", "派对", "安静", "K-pop", "J-pop"]
        case "bodian":
            return ["学习", "睡眠", "通勤", "跑步", "开车", "City Walk", "自习室", "放松", "运动", "治愈",
                    "心流推荐", "怀旧", "治愈系", "轻音乐", "白噪音"]
        case "migu":
            return ["流行", "摇滚", "电子", "民谣", "说唱", "古典", "华语", "欧美", "日韩", "爵士", "轻音乐", "古风",
                    "通勤", "运动", "睡眠", "学习", "开车", "放松", "聚会", "治愈", "怀旧", "咖啡馆", "散步",
                    "开心", "伤感", "浪漫", "励志", "轻松", "安静", "晚安", "清晨", "特色模式",
                    "跑步", "健身", "工作", "旅行", "派对", "自习室", "做家务", "K-pop", "J-pop", "国语", "粤语"]
        case "spotify":
            return ["Home推荐流", "AI DJ", "Radio", "Daylist", "Time Capsule", "Your Daily Drive", "Blend",
                    "Blend好友混合歌单", "专辑推荐", "艺人推荐", "流派推荐", "情绪模式", "活动模式"]
        case "youtube-music", "youtube":
            return ["My Mix", "Artist Mix", "Genre Mix", "运动", "专注", "放松", "睡眠", "通勤", "学习", "工作",
                    "开车", "治愈", "怀旧", "流行", "摇滚", "电子", "民谣", "说唱", "古典", "Radio", "Samples",
                    "Activity Mix", "全量场景Mix"]
        case "applemusic":
            return ["Get Up! Mix", "个人电台", "Apple Music 1电台", "类型电台", "音乐回忆/Replay年度回顾",
                    "音乐回忆/Replay月度回顾", "Favourites Mix", "Chill Mix", "New Music Mix",
                    "流派电台", "情绪电台", "场景电台", "艺人电台", "唱片公司电台"]
        default:
            return []
        }
    }

    static func exploreOtherCategories(for provider: MusicProvider) -> [String] {
        []
    }

    static func exploreChartNames(for provider: MusicProvider) -> [String] {
        []
    }

    @MainActor
    static func features(for home: AggregateProviderHome) -> [AggregateFeature] {
        let provider = home.provider
        var result: [AggregateFeature] = []
        var seen = Set<String>()

        func add(
            id: String,
            title: String,
            caption: String,
            action: AggregateFeatureAction,
            tracks: [Track] = []
        ) {
            guard seen.insert(id).inserted,
                  !result.contains(where: { $0.headline == title }) else { return }
            result.append(AggregateFeature(
                id: id,
                provider: provider,
                coverURL: nil,
                headline: title,
                caption: caption,
                detail: provider.name,
                action: action,
                tracks: tracks
            ))
        }

        if provider.isBilibiliSearchProvider {
            let entries = [
                ("每日音乐推荐", "每日音乐推荐"),
                ("宝藏音乐推荐", "宝藏音乐推荐"),
                ("热门歌曲", "热门歌曲"),
                ("宝藏歌曲", "宝藏歌曲"),
                ("音乐合集", "音乐合集"),
                ("精选音乐", "精选音乐")
            ]
            for (title, query) in entries where provider.supports(.searchSongs) {
                add(
                    id: "bilibili-search:\(query)",
                    title: title,
                    caption: "视频搜索",
                    action: .open(.searchKind(SearchKindRoute(
                        query: query,
                        kind: .songs,
                        source: .platform(provider)
                    )))
                )
            }
            return result
        }

        if provider.supports(.recommendedSongs) || provider.supports(.personalFM) || provider.supports(.dailySongs) {
            switch provider.rawValue {
            case "qishui":
                break
            case "kugou":
                add(id: "core:default", title: "默认模式", caption: "直接播放", action: .roamingMode(provider, "recommended"))
                add(id: "core:familiar", title: "熟悉模式", caption: "直接播放", action: .roamingMode(provider, "familiar"))
                add(id: "core:fresh", title: "尝鲜模式", caption: "直接播放", action: .roamingMode(provider, "explore"))
            case "spotify":
                add(id: "core:daily-mix", title: "Daily Mix", caption: "直接播放", action: .roamingMode(provider, "recommended"))
                add(id: "core:discover-weekly", title: "Discover Weekly", caption: "直接播放", action: .roamingMode(provider, "explore"))
                add(id: "core:release-radar", title: "Release Radar", caption: "直接播放", action: .roamingMode(provider, "daily"))
            case "youtube-music", "youtube":
                add(id: "core:supermix", title: "Supermix", caption: "直接播放", action: .roamingMode(provider, "recommended"))
                add(id: "core:discover-mix", title: "Discover Mix", caption: "直接播放", action: .roamingMode(provider, "explore"))
                add(id: "core:new-release-mix", title: "New Release Mix", caption: "直接播放", action: .roamingMode(provider, "daily"))
            case "applemusic":
                add(id: "core:favorites-mix", title: "Favorites Mix", caption: "直接播放", action: .roamingMode(provider, "familiar"))
                add(id: "core:new-music-mix", title: "New Music Mix", caption: "直接播放", action: .roamingMode(provider, "daily"))
                add(id: "core:chill-mix", title: "Chill Mix", caption: "直接播放", action: .roamingMode(provider, "explore"))
            default:
                add(id: "core:default", title: "默认模式", caption: "直接播放", action: .roamingMode(provider, "recommended"))
                add(id: "core:familiar", title: "熟悉模式", caption: "直接播放", action: .roamingMode(provider, "familiar"))
                add(id: "core:explore", title: "探索模式", caption: "直接播放", action: .roamingMode(provider, "explore"))
            }
            add(id: "other-modes", title: "其他模式", caption: "进入独立页", action: .open(.aggregate(.qishuiModes(provider))))
        }

        if provider == .qishui {
            for scene in AggregateRecommendationModes.preferredScenes(for: provider, available: home.scenes) {
                add(
                    id: "scene:\(scene.id)",
                    title: scene.title,
                    caption: "听歌模式",
                    action: .qishuiScene(scene)
                )
            }
            if provider.supports(.recommendedSongs) {
                add(id: "shortcut:guess", title: "猜你喜欢", caption: "直接播放", action: .roamingMode(provider, "recommended"))
            }
            if provider.supports(.dailySongs) {
                add(id: "shortcut:daily", title: "每日推荐", caption: "直接播放", action: .roamingMode(provider, "daily"))
            }
            if provider.supports(.personalFM) {
                add(id: "shortcut:recommendation", title: "推荐模式", caption: "进入独立页", action: .open(.aggregate(.qishuiModes(provider))))
            }
            if provider.supports(.recommendedSongs) {
                add(id: "shortcut:new", title: "新歌推荐", caption: "直接播放", action: .roamingMode(provider, "daily"))
            }
            add(
                id: "other-modes:\(provider.rawValue)",
                title: "其他模式",
                caption: "进入独立页",
                action: .open(.aggregate(.qishuiModes(provider)))
            )
        } else if provider == .netease {
            if home.isSignedIn, provider.supports(.intelligenceList) {
                add(id: "heartbeat", title: "心动模式", caption: "智能推荐", action: .roamingMode(provider, "heartbeat"))
            }
            if provider.supports(.personalFM), !home.scenes.isEmpty {
                for scene in AggregateRecommendationModes.preferredScenes(for: provider, available: home.scenes) {
                    add(
                        id: "scene:\(scene.id)",
                        title: scene.title,
                        caption: "私人漫游",
                        action: .platformScene(provider, scene)
                    )
                }
                let extraSceneCount = home.scenes.count - Set(AggregateRecommendationModes
                    .preferredScenes(for: provider, available: home.scenes)
                    .map(\.id)).count
                if extraSceneCount > 0 {
                    add(
                        id: "other-modes:\(provider.rawValue)",
                        title: "其他模式",
                        caption: "平台返回的私人漫游场景",
                        action: .open(.aggregate(.qishuiModes(provider)))
                    )
                }
            }
            if provider.supports(.dailySongs), !home.daily.isEmpty {
                add(
                    id: "daily:\(home.id)",
                    title: home.dailyTitle,
                    caption: "每日推荐",
                    action: .open(.aggregate(.daily(provider))),
                    tracks: home.daily
                )
            }
            if provider.supports(.recommendedSongs) {
                add(id: "guess", title: "猜你喜欢", caption: "直接播放", action: .roamingMode(provider, "recommended"))
            }
            if provider.supports(.personalizedSuggestions), !home.suggestions.likedTracks.isEmpty {
                add(
                    id: "similar-songs",
                    title: "相似歌曲",
                    caption: "直接播放",
                    action: .open(.aggregate(.liked(provider))),
                    tracks: home.suggestions.likedTracks
                )
            }
            if provider.supports(.similarArtists), provider.supports(.artistDetail) {
                add(id: "similar-artists", title: "相似艺人", caption: "直接播放", action: .similarArtists(provider))
            }
        } else {
            if provider.homeModules.contains(.scenes), !home.scenes.isEmpty {
                let preferred = AggregateRecommendationModes.preferredScenes(for: provider, available: home.scenes)
                let preferredIDs = Set(preferred.map(\.id))
                for scene in preferred {
                    add(
                        id: "scene:\(provider.rawValue):\(scene.id)",
                        title: scene.title,
                        caption: "推荐模式",
                        action: .platformScene(provider, scene)
                    )
                }
                if home.scenes.contains(where: { !preferredIDs.contains($0.id) }) {
                    add(
                        id: "other-modes:\(provider.rawValue)",
                        title: "其他模式",
                        caption: "平台返回的全部场景",
                        action: .open(.aggregate(.qishuiModes(provider)))
                    )
                }
            }
            if provider == .qq, provider.supports(.personalFM) {
                add(id: "guess:\(provider.rawValue)", title: "猜你喜欢", caption: "直接播放", action: .qqScene)
            }
            if provider.supports(.dailySongs), !home.daily.isEmpty {
                add(
                    id: "daily:\(home.id)",
                    title: home.dailyTitle,
                    caption: "每日推荐",
                    action: .open(.aggregate(.daily(provider))),
                    tracks: home.daily
                )
            }
            if provider.supports(.personalizedSuggestions), !home.suggestions.likedTracks.isEmpty {
                add(
                    id: "similar-songs:\(provider.rawValue)",
                    title: "相似歌曲",
                    caption: "直接播放",
                    action: .open(.aggregate(.liked(provider))),
                    tracks: home.suggestions.likedTracks
                )
            }
            if provider.supports(.similarArtists), provider.supports(.artistDetail) {
                add(id: "similar-artists:\(provider.rawValue)", title: "相似艺人", caption: "直接播放", action: .similarArtists(provider))
            }

            switch provider.rawValue {
            case "qq":
                if provider.supports(.personalFM) { add(id: "shortcut:guess", title: "猜你喜欢", caption: "直接播放", action: .qqScene) }
                if provider.supports(.dailySongs) { add(id: "shortcut:daily30", title: "每日30首", caption: "直接播放", action: .roamingMode(provider, "daily")) }
                if provider.supports(.likedSongs) { add(id: "shortcut:collected", title: "百万收藏", caption: "直接播放", action: .roamingMode(provider, "familiar")) }
                if provider.supports(.personalFM) { add(id: "shortcut:artist", title: "歌手漫游", caption: "直接播放", action: .roamingMode(provider, "explore")) }
                if provider.supports(.recommendedSongs) { add(id: "shortcut:new", title: "新歌推荐", caption: "直接播放", action: .roamingMode(provider, "daily")) }
            case "kugou":
                if provider.supports(.recommendedSongs) { add(id: "shortcut:guess", title: "猜你喜欢", caption: "直接播放", action: .roamingMode(provider, "recommended")) }
                if provider.supports(.dailySongs) { add(id: "shortcut:daily", title: "每日推荐", caption: "直接播放", action: .roamingMode(provider, "daily")) }
                if provider.supports(.likedSongs) { add(id: "shortcut:collected", title: "百万收藏", caption: "直接播放", action: .roamingMode(provider, "familiar")) }
            case "qishui":
                if provider.supports(.recommendedSongs) { add(id: "shortcut:guess", title: "猜你喜欢", caption: "直接播放", action: .roamingMode(provider, "recommended")) }
                if provider.supports(.dailySongs) { add(id: "shortcut:daily", title: "每日推荐", caption: "直接播放", action: .roamingMode(provider, "daily")) }
                if provider.supports(.personalFM) { add(id: "shortcut:recommendation", title: "推荐模式", caption: "进入独立页", action: .open(.aggregate(.qishuiModes(provider)))) }
                if provider.supports(.recommendedSongs) { add(id: "shortcut:new", title: "新歌推荐", caption: "直接播放", action: .roamingMode(provider, "daily")) }
            case "kuwo":
                if provider.supports(.recommendedSongs) { add(id: "shortcut:guess", title: "猜你喜欢", caption: "直接播放", action: .roamingMode(provider, "recommended")) }
                if provider.supports(.dailySongs) { add(id: "shortcut:daily", title: "每日推荐", caption: "进入独立页", action: .open(.aggregate(.daily(provider)))) }
                if provider.supports(.personalFM) { add(id: "shortcut:private-fm", title: "私人FM", caption: "直接播放", action: .roamingMode(provider, "fm:default")) }
                if provider.supports(.recommendedSongs) { add(id: "shortcut:radio", title: "个性电台", caption: "直接播放", action: .roamingMode(provider, "explore")) }
            case "bodian":
                if provider.supports(.recommendedSongs) { add(id: "shortcut:guess", title: "猜你喜欢", caption: "直接播放", action: .roamingMode(provider, "recommended")) }
                if provider.supports(.dailySongs) { add(id: "shortcut:daily", title: "每日歌单", caption: "进入独立页", action: .open(.aggregate(.daily(provider)))) }
                if provider.supports(.personalFM) { add(id: "shortcut:radio", title: "场景电台", caption: "直接播放", action: .roamingMode(provider, "explore")) }
            case "migu":
                if provider.supports(.personalFM) { add(id: "shortcut:private-fm", title: "私人FM", caption: "直接播放", action: .roamingMode(provider, "fm:default")) }
                if provider.supports(.recommendedSongs) { add(id: "shortcut:guess", title: "猜你喜欢", caption: "直接播放", action: .roamingMode(provider, "recommended")) }
                if provider.supports(.dailySongs) { add(id: "shortcut:daily", title: "每日推荐", caption: "进入独立页", action: .open(.aggregate(.daily(provider)))) }
                if provider.supports(.personalizedSuggestions) { add(id: "shortcut:similar-songs", title: "相似歌曲", caption: "直接播放", action: .roamingMode(provider, "similar")) }
            case "spotify":
                if provider.supports(.personalFM) { add(id: "shortcut:dj", title: "AI DJ", caption: "进入连续播放", action: .roamingMode(provider, "recommended")) }
                if provider.supports(.personalFM) { add(id: "shortcut:radio", title: "Radio", caption: "直接播放", action: .roamingMode(provider, "explore")) }
            case "youtube-music", "youtube":
                if provider.supports(.recommendedSongs) { add(id: "shortcut:my-mix", title: "My Mix", caption: "直接播放", action: .roamingMode(provider, "recommended")) }
                if provider.supports(.personalFM) { add(id: "shortcut:radio", title: "Radio", caption: "直接播放", action: .roamingMode(provider, "fm:default")) }
            case "applemusic":
                if provider.supports(.dailySongs) { add(id: "shortcut:get-up", title: "Get Up! Mix", caption: "直接播放", action: .roamingMode(provider, "daily")) }
                if provider.supports(.personalFM) { add(id: "shortcut:personal-radio", title: "个人电台", caption: "直接播放", action: .roamingMode(provider, "fm:default")) }
            default:
                break
            }

            for slot in home.songSlots {
                guard case .songs(let tracks) = home.discovery.contents[slot], !tracks.isEmpty else { continue }
                add(
                    id: "home-songs:\(provider.rawValue):\(slot.rawValue)",
                    title: provider.homeTitle(for: slot),
                    caption: "推荐歌曲",
                    action: .open(.aggregate(.discovery(provider, slot))),
                    tracks: tracks
                )
            }
        }

        return result
    }
}
