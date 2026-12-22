import XCTest

extension XCUIApplication {
    static func kessik(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-KessikUITest"] + arguments
        return app
    }
}
