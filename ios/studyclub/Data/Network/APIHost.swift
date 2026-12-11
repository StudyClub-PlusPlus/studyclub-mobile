import Foundation

/// API host from Info.plist (`API_HOST` in Config.xcconfig). Falls back to production.
enum APIHost {
    static let root: URL = TimeZoneCatalog.resolvedAPIURL()
}
