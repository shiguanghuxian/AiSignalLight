import XCTest
@testable import AiSignalLightAppSupport

final class SessionDisplayTitleResolverTests: XCTestCase {
    func testWorkingDirectoryUsesLastFolderName() {
        XCTAssertEqual(
            SessionDisplayTitleResolver.title(
                sessionKey: "019e6ce1-eabc-7492-9d7b-32147202ce40",
                workingDirectory: "/Users/me/AgentHub"
            ),
            "AgentHub"
        )
    }

    func testLegacyCwdSessionKeyUsesLastFolderName() {
        XCTAssertEqual(
            SessionDisplayTitleResolver.title(
                sessionKey: "cwd:/Users/me/AgentHub",
                workingDirectory: nil
            ),
            "AgentHub"
        )
    }

    func testPlainSessionIDFallsBackToUntitled() {
        XCTAssertEqual(
            SessionDisplayTitleResolver.title(
                sessionKey: "019e6ce1-eabc-7492-9d7b-32147202ce40",
                workingDirectory: nil
            ),
            "session:untitled"
        )
    }

    func testEmptyAndRootDirectoriesFallBack() {
        XCTAssertEqual(
            SessionDisplayTitleResolver.title(sessionKey: "session-id", workingDirectory: ""),
            "session:untitled"
        )
        XCTAssertEqual(
            SessionDisplayTitleResolver.title(sessionKey: "session-id", workingDirectory: "/"),
            "session:untitled"
        )
        XCTAssertEqual(
            SessionDisplayTitleResolver.title(sessionKey: "cwd:/", workingDirectory: nil),
            "session:untitled"
        )
    }

    func testTrailingSlashPathUsesFolderName() {
        XCTAssertEqual(
            SessionDisplayTitleResolver.title(
                sessionKey: "session-id",
                workingDirectory: "/Users/me/AgentHub/"
            ),
            "AgentHub"
        )
    }

    func testWorkingDirectoryBeatsCwdSessionKey() {
        XCTAssertEqual(
            SessionDisplayTitleResolver.title(
                sessionKey: "cwd:/Users/me/OldProject",
                workingDirectory: "/Users/me/NewProject"
            ),
            "NewProject"
        )
    }
}
