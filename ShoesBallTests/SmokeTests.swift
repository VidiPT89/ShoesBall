import XCTest
@testable import ShoesBallCore

final class BootCatalogTests: XCTestCase {
    func testCatalogHasThirtySixBootsInSixFamilies() {
        XCTAssertEqual(BootCatalog.all.count, 36)
        for family in BootFamily.allCases {
            XCTAssertEqual(BootCatalog.models(in: family).count, 6, "\(family)")
        }
        XCTAssertEqual(Set(BootCatalog.all.map(\.name)).count, 36)
        XCTAssertEqual(BootCatalog.all.map(\.id), Array(0..<36))
    }

    func testEveryBootTradesSomethingForSomething() {
        for boot in BootCatalog.all {
            let e = boot.effects
            XCTAssertNotEqual(e, BootEffects(), "\(boot.name) changes nothing")
        }
    }
}
