import Foundation
import Testing
@testable import swift_executable

@MainActor
struct UpdaterTests {
    @Test func versions() {
        #expect(Updater.isNewer("1.10.0", than: "1.9.2"), "versions compare as numbers, not text")
        #expect(Updater.isNewer("v1.7.0", than: "1.6.0"), "a tag's v is ignored")
        #expect(Updater.isNewer("2.0.0", than: "1.99.99"), "major wins")
        #expect(!Updater.isNewer("1.6.0", than: "1.6.0"), "the same version is no update")
        #expect(!Updater.isNewer("1.7", than: "1.7.0"), "a missing part is 0")
        #expect(!Updater.isNewer("1.5.9", than: "1.6.0"), "an older release is no update")
        #expect(Updater.isNewer("0.0.1", than: "garbage"), "an unreadable installed version is 0.0.0")
    }

    @Test func releaseParsing() throws {
        let json = Data("""
            {"tag_name": "v1.7.0", "html_url": "https://github.com/o/r/releases/tag/v1.7.0",
             "assets": [
               {"name": "Tack-v1.7.0-intel.zip", "browser_download_url": "https://x/intel.zip"},
               {"name": "Tack-v1.7.0-apple-silicon.zip", "browser_download_url": "https://x/arm.zip"}]}
            """.utf8)
        let arm = try Updater.release(from: json, appleSilicon: true)
        #expect(arm?.version == "1.7.0", "the version drops the tag's v: \(String(describing: arm))")
        #expect(arm?.download.absoluteString == "https://x/arm.zip", "Apple silicon gets its own zip")
        let intel = try Updater.release(from: json, appleSilicon: false)
        #expect(intel?.download.absoluteString == "https://x/intel.zip", "Intel gets its own zip")

        let half = Data(#"{"tag_name": "v1.8.0", "html_url": "https://x", "assets": []}"#.utf8)
        #expect(try Updater.release(from: half, appleSilicon: true) == nil, "no zip yet is no update")

        let repo = Data(#"{"name": "tack", "stargazers_count": 42, "forks_count": 3}"#.utf8)
        #expect(try Updater.stars(from: repo) == 42, "the star count comes from stargazers_count")
    }
}
