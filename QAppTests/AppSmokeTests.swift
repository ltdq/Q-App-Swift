import XCTest
@testable import QApp
import QAppCore

/// 仅在 Xcode（iOS 模拟器/真机）运行：校验 app bundle 配置与 QAppCore 链接。
final class AppSmokeTests: XCTestCase {
    func testBundleIdentityMatchesSpec() {
        let bundle = Bundle.main
        XCTAssertEqual(bundle.bundleIdentifier, "org.cy.qna")
        XCTAssertEqual(bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, "Q&A")
    }

    func testCoreIsLinkedAndReachable() {
        let question = Question(
            stem: "题干",
            options: [Option(text: "甲", correct: true), Option(text: "乙")]
        )
        XCTAssertEqual(question.heading, "单选题")
        XCTAssertEqual(StudyStore.suggestedImportName(for: URL(fileURLWithPath: "/tmp/示例.JSON")), "示例")
    }
}
