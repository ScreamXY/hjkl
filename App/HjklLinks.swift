import Foundation

/// The public pages App Review requires: a privacy policy reachable from inside the app (guideline 5.1.1(i)),
/// and a support page. App Store Connect uses the same two URLs. Their source lives in the portal repository
/// ScreamXY/screamxy.github.io under `apps/hjkl/`.
enum HjklLinks {
    static let contactEmail = "screamcode@gmail.com"
    static let contact = URL(string: "mailto:" + contactEmail)!
    static let privacyPolicy = URL(string: "https://screamxy.github.io/apps/hjkl/privacy/")!
    static let support = URL(string: "https://screamxy.github.io/apps/hjkl/")!
}
