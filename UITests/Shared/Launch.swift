import XCTest

extension XCUIApplication {
    /// The app in test mode, with the fake agent so that nothing connects to a Mac.
    static func kessik(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-KessikUITest", "-KessikFakeAgent"] + arguments
        return app
    }
}
