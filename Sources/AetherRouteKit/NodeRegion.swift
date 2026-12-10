import Foundation

/// Infers the region a proxy node is named after, for display only.
///
/// Node names are free text written by subscription authors, so matching is
/// deliberately conservative: a Latin code or place name must be a whole word
/// of the name. Substring matching read `SS-Proxy-AUTO` as Australia (`AU`),
/// `NODE-1` as Germany (`DE`) and `PLUS` as the United States (`US`); a
/// missing flag is harmless, a wrong one is misleading.
public struct NodeRegion: Equatable, Sendable {
    /// ISO 3166-1 alpha-2 code, except `UK`, which subscriptions use for GB.
    public let code: String
    public let flag: String

    private static let cacheLock = NSLock()
    nonisolated(unsafe) private static var resolvedCache: [String: NodeRegion?] = [:]
    private static let maxCacheEntries = 2_048

    /// Resolves the region named by `name`, or `nil` when the name does not
    /// clearly name one.
    public static func resolve(from name: String) -> NodeRegion? {
        guard !name.isEmpty else { return nil }
        if let cached = cacheLock.withLock({ resolvedCache[name] }) {
            return cached
        }
        let resolved = computeRegion(from: name)
        cacheLock.withLock {
            if resolvedCache.count >= maxCacheEntries {
                resolvedCache.removeAll(keepingCapacity: true)
            }
            resolvedCache[name] = resolved
        }
        return resolved
    }

    /// Resolves a known region or synthesizes a regional-indicator flag directly
    /// from a two-letter ISO country code (normalizing `"GB"` to `"UK"`).
    public static func fromCountryCode(_ rawCode: String) -> NodeRegion? {
        let normalized = rawCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        guard normalized.unicodeScalars.count == 2,
              normalized.unicodeScalars.allSatisfy({ $0.value >= 0x41 && $0.value <= 0x5A }) else {
            return nil
        }
        if let entry = catalog.first(where: { $0.region.code == normalized || $0.aliasCodes.contains(normalized) }) {
            return entry.region
        }
        let flag = String(
            String.UnicodeScalarView(
                normalized.unicodeScalars.compactMap { Unicode.Scalar(0x1F1E6 + ($0.value - 0x41)) }
            )
        )
        return NodeRegion(code: normalized, flag: flag)
    }

    private static let capacityAndRateUnits: Set<String> = [
        "B", "KB", "MB", "GB", "TB", "PB",
        "KIB", "MIB", "GIB", "TIB", "PIB",
        "BPS", "KBPS", "MBPS", "GBPS", "TBPS",
    ]

    private static func computeRegion(from name: String) -> NodeRegion? {
        guard !SubscriptionNoticeClassifier.isNotice(name) else {
            return nil
        }
        if let embedded = embeddedFlag(in: name) {
            return embedded
        }
        let words = nonUnitLatinWords(in: name)
        for entry in catalog {
            if entry.cjkNames.contains(where: name.contains) {
                return entry.region
            }
            if entry.latinNames.contains(where: { containsPhrase($0, in: words) }) {
                return entry.region
            }
        }
        return nil
    }

    /// Evaluates whether a proxy group member matches a user search query by
    /// node name, protocol name, transport name, dialer proxy, or resolved
    /// region aliases (flag, ISO code, Latin/CJK place names), without
    /// false-positive partial word matches.
    public static func matchesSearch(
        member: String,
        protocolName: String? = nil,
        transportName: String? = nil,
        dialerProxy: String? = nil,
        query: String
    ) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        if matchesSingleToken(
            member: member,
            protocolName: protocolName,
            transportName: transportName,
            dialerProxy: dialerProxy,
            token: trimmed
        ) {
            return true
        }
        let tokens = trimmed.split(whereSeparator: \.isWhitespace).map(String.init)
        guard tokens.count > 1 else { return false }
        return tokens.allSatisfy { token in
            matchesSingleToken(
                member: member,
                protocolName: protocolName,
                transportName: transportName,
                dialerProxy: dialerProxy,
                token: token
            )
        }
    }

    private static func matchesSingleToken(
        member: String,
        protocolName: String?,
        transportName: String?,
        dialerProxy: String?,
        token: String
    ) -> Bool {
        if member.localizedCaseInsensitiveContains(token) {
            return true
        }
        if let protocolName, protocolName.localizedCaseInsensitiveContains(token) {
            return true
        }
        if let transportName, transportName.localizedCaseInsensitiveContains(token) {
            return true
        }
        if let dialerProxy, dialerProxy.localizedCaseInsensitiveContains(token) {
            return true
        }
        guard let region = resolve(from: member) else { return false }
        if region.code.localizedCaseInsensitiveContains(token) || region.flag.contains(token) {
            return true
        }
        if let entry = catalog.first(where: { $0.region.code == region.code }) {
            if entry.cjkNames.contains(where: { $0.localizedCaseInsensitiveContains(token) }) {
                return true
            }
            if entry.aliasCodes.contains(where: { $0.localizedCaseInsensitiveContains(token) }) {
                return true
            }
            if entry.latinNames.contains(where: {
                $0.joined(separator: " ").localizedCaseInsensitiveContains(token)
            }) {
                return true
            }
        }
        return false
    }

    public static func filterMembers(
        _ members: [String],
        protocolByName: [String: String] = [:],
        transportByName: [String: String] = [:],
        dialerByName: [String: String] = [:],
        query: String,
        hideTimedOut: Bool,
        isTimedOut: (String) -> Bool,
        selectedMember: String?
    ) -> [String] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedQuery.isEmpty && !hideTimedOut {
            return members
        }
        return members.filter { member in
            if hideTimedOut && member != selectedMember && isTimedOut(member) {
                return false
            }
            guard !trimmedQuery.isEmpty else { return true }
            return matchesSearch(
                member: member,
                protocolName: protocolByName[member],
                transportName: transportByName[member],
                dialerProxy: dialerByName[member],
                query: trimmedQuery
            )
        }
    }

    // MARK: - Matching

    /// A flag emoji written into the name is the author's own statement and
    /// wins over any word in it.
    private static func embeddedFlag(in name: String) -> NodeRegion? {
        for character in name {
            let scalars = character.unicodeScalars.map(\.value)
            guard scalars.count == 2,
                  scalars.allSatisfy({ (0x1F1E6...0x1F1FF).contains($0) })
            else { continue }
            let code = String(
                String.UnicodeScalarView(
                    scalars.compactMap { Unicode.Scalar($0 - 0x1F1E6 + 0x41) }
                )
            )
            if let entry = catalog.first(where: { $0.region.code == code || $0.aliasCodes.contains(code) }) {
                return entry.region
            }
            return NodeRegion(code: code, flag: String(character))
        }
        return nil
    }

    /// Upper-cased Latin words, omitting storage or bandwidth units that
    /// immediately follow a number (such as `154.92 GB`, `100GB`, `10 Gbps`)
    /// so `GB` in a byte count is never misread as Great Britain.
    private static func nonUnitLatinWords(in name: String) -> [String] {
        var words: [String] = []
        var current = ""
        var currentIsDigit = false
        var afterNumber = false

        func flush() {
            guard !current.isEmpty else { return }
            let upper = current.uppercased()
            current = ""
            if currentIsDigit {
                words.append(upper)
                afterNumber = true
            } else {
                if !(afterNumber && capacityAndRateUnits.contains(upper)) {
                    words.append(upper)
                }
                afterNumber = false
            }
        }

        for scalar in name.unicodeScalars {
            let v = scalar.value
            let isLetter = (v >= 0x41 && v <= 0x5A) || (v >= 0x61 && v <= 0x7A)
            let isDigit = v >= 0x30 && v <= 0x39
            if isLetter || isDigit {
                if !current.isEmpty, isDigit != currentIsDigit {
                    flush()
                }
                currentIsDigit = isDigit
                current.unicodeScalars.append(scalar)
            } else {
                flush()
                let isHorizontalSpace = v == 0x20 || v == 0x09 || v == 0xA0
                let isDecimalPoint = v == 0x2E && afterNumber
                if !isHorizontalSpace && !isDecimalPoint {
                    afterNumber = false
                }
            }
        }
        flush()
        return words
    }

    private static func containsPhrase(_ phrase: [String], in words: [String]) -> Bool {
        guard !phrase.isEmpty, words.count >= phrase.count else { return false }
        for start in 0...(words.count - phrase.count)
            where words[start..<(start + phrase.count)].elementsEqual(phrase) {
            return true
        }
        return false
    }

    // MARK: - Catalog

    private struct Entry {
        let region: NodeRegion
        var aliasCodes: [String] = []
        /// Whole-word Latin names, each a sequence of upper-cased words.
        let latinNames: [[String]]
        /// CJK names are matched as substrings: they carry no word breaks and
        /// do not collide the way two-letter codes do.
        let cjkNames: [String]
    }

    private static func entry(
        _ code: String,
        _ flag: String,
        aliases: [String] = [],
        includeCodeAsLatinWord: Bool = true,
        latin: [String],
        cjk: [String]
    ) -> Entry {
        let baseCodes = includeCodeAsLatinWord ? ([code] + aliases) : aliases
        return Entry(
            region: NodeRegion(code: code, flag: flag),
            aliasCodes: aliases,
            latinNames: (baseCodes + latin).map {
                $0.split(separator: " ").map { $0.uppercased() }
            },
            cjkNames: cjk
        )
    }

    private static let catalog: [Entry] = [
        entry("HK", "🇭🇰", latin: ["Hong Kong", "HongKong"], cjk: ["香港"]),
        entry("JP", "🇯🇵", latin: ["Japan", "Tokyo", "Osaka"], cjk: ["日本", "东京", "大阪"]),
        entry("US", "🇺🇸", aliases: ["USA"], latin: ["United States", "America", "Los Angeles", "San Jose", "Seattle", "Silicon Valley", "New York", "Dallas", "Chicago", "Miami"], cjk: ["美国", "硅谷", "洛杉矶", "圣何塞", "西雅图", "纽约", "达拉斯", "芝加哥"]),
        entry("SG", "🇸🇬", latin: ["Singapore"], cjk: ["新加坡", "狮城"]),
        entry("TW", "🇹🇼", latin: ["Taiwan", "Taipei"], cjk: ["台湾", "台北", "新北", "高雄"]),
        entry("KR", "🇰🇷", latin: ["Korea", "Seoul", "Chuncheon"], cjk: ["韩国", "首尔", "春川"]),
        entry("UK", "🇬🇧", aliases: ["GB"], latin: ["United Kingdom", "Britain", "London"], cjk: ["英国", "伦敦"]),
        entry("DE", "🇩🇪", latin: ["Germany", "Frankfurt", "Berlin"], cjk: ["德国", "法兰克福", "柏林"]),
        entry("FR", "🇫🇷", latin: ["France", "Paris"], cjk: ["法国", "巴黎"]),
        entry("CA", "🇨🇦", latin: ["Canada", "Toronto", "Vancouver", "Montreal"], cjk: ["加拿大", "多伦多", "温哥华", "蒙特利尔"]),
        entry("AU", "🇦🇺", latin: ["Australia", "Sydney", "Melbourne"], cjk: ["澳大利亚", "澳洲", "悉尼", "墨尔本"]),
        entry("NL", "🇳🇱", latin: ["Netherlands", "Holland", "Amsterdam"], cjk: ["荷兰", "阿姆斯特丹"]),
        entry("CH", "🇨🇭", latin: ["Switzerland", "Zurich", "Geneva"], cjk: ["瑞士", "苏黎世", "日内瓦"]),
        entry("SE", "🇸🇪", latin: ["Sweden", "Stockholm"], cjk: ["瑞典", "斯德哥尔摩"]),
        entry("NO", "🇳🇴", includeCodeAsLatinWord: false, latin: ["Norway", "Oslo"], cjk: ["挪威", "奥斯陆"]),
        entry("FI", "🇫🇮", latin: ["Finland", "Helsinki"], cjk: ["芬兰", "赫尔辛基"]),
        entry("DK", "🇩🇰", latin: ["Denmark", "Copenhagen"], cjk: ["丹麦", "哥本哈根"]),
        entry("IE", "🇮🇪", includeCodeAsLatinWord: false, latin: ["Ireland", "Dublin"], cjk: ["爱尔兰", "都柏林"]),
        entry("IT", "🇮🇹", includeCodeAsLatinWord: false, latin: ["Italy", "Milan", "Rome"], cjk: ["意大利", "米兰", "罗马"]),
        entry("ES", "🇪🇸", includeCodeAsLatinWord: false, latin: ["Spain", "Madrid", "Barcelona"], cjk: ["西班牙", "马德里", "巴塞罗那"]),
        entry("PT", "🇵🇹", includeCodeAsLatinWord: false, latin: ["Portugal", "Lisbon"], cjk: ["葡萄牙", "里斯本"]),
        entry("PL", "🇵🇱", latin: ["Poland", "Warsaw"], cjk: ["波兰", "华沙"]),
        entry("AT", "🇦🇹", includeCodeAsLatinWord: false, latin: ["Austria", "Vienna"], cjk: ["奥地利", "维也纳"]),
        entry("BE", "🇧🇪", includeCodeAsLatinWord: false, latin: ["Belgium", "Brussels"], cjk: ["比利时", "布鲁塞尔"]),
        entry("RU", "🇷🇺", latin: ["Russia", "Moscow"], cjk: ["俄罗斯", "莫斯科"]),
        entry("UA", "🇺🇦", latin: ["Ukraine", "Kyiv"], cjk: ["乌克兰", "基辅"]),
        entry("TR", "🇹🇷", latin: ["Turkey", "Istanbul"], cjk: ["土耳其", "伊斯坦布尔"]),
        entry("IN", "🇮🇳", includeCodeAsLatinWord: false, latin: ["India", "Mumbai", "Bangalore"], cjk: ["印度", "孟买", "班加罗尔"]),
        entry("MY", "🇲🇾", includeCodeAsLatinWord: false, latin: ["Malaysia", "Kuala Lumpur"], cjk: ["马来西亚", "吉隆坡"]),
        entry("TH", "🇹🇭", latin: ["Thailand", "Bangkok"], cjk: ["泰国", "曼谷"]),
        entry("VN", "🇻🇳", latin: ["Vietnam", "Ho Chi Minh", "Hanoi"], cjk: ["越南", "胡志明", "河内"]),
        entry("PH", "🇵🇭", latin: ["Philippines", "Manila"], cjk: ["菲律宾", "马尼拉"]),
        entry("ID", "🇮🇩", includeCodeAsLatinWord: false, latin: ["Indonesia", "Jakarta"], cjk: ["印度尼西亚", "印尼", "雅加达"]),
        entry("AE", "🇦🇪", aliases: ["UAE"], latin: ["Dubai", "Abu Dhabi"], cjk: ["阿联酋", "迪拜"]),
        entry("IL", "🇮🇱", includeCodeAsLatinWord: false, latin: ["Israel", "Tel Aviv"], cjk: ["以色列", "特拉维夫"]),
        entry("ZA", "🇿🇦", latin: ["South Africa", "Johannesburg"], cjk: ["南非", "约翰内斯堡"]),
        entry("BR", "🇧🇷", latin: ["Brazil", "Sao Paulo"], cjk: ["巴西", "圣保罗"]),
        entry("AR", "🇦🇷", includeCodeAsLatinWord: false, latin: ["Argentina", "Buenos Aires"], cjk: ["阿根廷", "布宜诺斯艾利斯"]),
        entry("CL", "🇨🇱", includeCodeAsLatinWord: false, latin: ["Chile", "Santiago"], cjk: ["智利", "圣地亚哥"]),
        entry("MX", "🇲🇽", latin: ["Mexico", "Mexico City"], cjk: ["墨西哥", "墨西哥城"]),
        entry("NZ", "🇳🇿", latin: ["New Zealand", "Auckland"], cjk: ["新西兰", "奥克兰"]),
        entry("MO", "🇲🇴", latin: ["Macau", "Macao"], cjk: ["澳门"]),
        entry("CN", "🇨🇳", includeCodeAsLatinWord: false, latin: ["China", "Beijing", "Shanghai", "Shenzhen", "Guangzhou"], cjk: ["中国", "北京", "上海", "深圳", "广州"]),
    ]
}
