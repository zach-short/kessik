import XCTest

extension XCUIApplication {
    /// The app in test mode. The test mode turns the fake agent on, so nothing connects to a Mac.
    static func kessik(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-KessikUITest"] + arguments
        return app
    }
}
