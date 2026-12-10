import XCTest
import Citadel
@testable import Kessik

/// First-run onboarding and the connect step flow (design 7, 6.2 and 6.3). Synthetic data only.
/// This file runs in both test bundles, because onboarding must work in both editions.
final class OnboardingTests: XCTestCase {
    // MARK: Gate

    func testTheFlowShowsOnlyOnAFreshPhone() {
        XCTAssertTrue(OnboardingGate.shouldShow(done: false, hasMacs: false))
        XCTAssertFalse(OnboardingGate.shouldShow(done: true, hasMacs: false))
        XCTAssertFalse(OnboardingGate.shouldShow(done: false, hasMacs: true))
        XCTAssertFalse(OnboardingGate.shouldShow(done: true, hasMacs: true))
    }

    func testTheFirstRunHasFourStepsInOrder() {
        XCTAssertEqual(OnboardingStep.allCases, [.welcome, .findMac, .logIn, .done])
        XCTAssertEqual(OnboardingStep.allCases.map(\.rawValue), [0, 1, 2, 3])
    }

    // MARK: Progress

    func testProgressLabelCountsFromOne() {
        XCTAssertEqual(StepProgress.label(count: 4, index: 0), "Step 1 of 4")
        XCTAssertEqual(StepProgress.label(count: 4, index: 3), "Step 4 of 4")
        XCTAssertEqual(StepProgress.label(count: 4, index: 9), "Step 4 of 4")
        XCTAssertEqual(StepProgress.label(count: 4, index: -1), "Step 1 of 4")
        XCTAssertEqual(StepProgress.label(count: 0, index: 0), "Step 1 of 1")
    }

    func testFlowStepKeepsOnePrimaryAndOnePlainButton() {
        let step = FlowStep(id: "x", eyebrow: "Add a Mac", question: "Is the Mac on?",
                            primary: CalmAction("Next", role: .plain) {},
                            secondary: CalmAction("Skip") {})
        XCTAssertEqual(step.primary?.role, .primary)
        XCTAssertEqual(step.secondary?.role, .plain)
    }

    // MARK: Mac draft

    func testAFoundMacFillsNameHostnameAndPort() {
        var draft = MacDraft()
        draft.pick(MacFinder.Found(name: "Studio", hostname: "mac-mini.local", port: 2222))
        XCTAssertEqual(draft.pickedName, "Studio")
        XCTAssertEqual(draft.name, "Studio")
        XCTAssertEqual(draft.hostname, "mac-mini.local")
        XCTAssertEqual(draft.port, 2222)
        XCTAssertTrue(draft.hasAddress)
        XCTAssertNil(draft.host, "no user name yet")
        draft.username = "me"
        XCTAssertEqual(draft.host?.address, "me@mac-mini.local:2222")
        XCTAssertEqual(draft.host?.name, "Studio")
    }

    func testAFoundMacWithoutAHostnameCannotContinue() {
        var draft = MacDraft(username: "me")
        draft.pick(MacFinder.Found(name: "Studio"))
        XCTAssertFalse(draft.hasAddress)
        XCTAssertNil(draft.host)
    }

    func testATypedAddressFillsWhatItHolds() {
        var draft = MacDraft()
        draft.enter(address: "  mac-mini.local ")
        XCTAssertEqual(draft.hostname, "mac-mini.local")
        XCTAssertEqual(draft.port, 22)
        XCTAssertEqual(draft.name, "mac-mini")
        XCTAssertEqual(draft.username, "")

        draft.enter(address: "me@studio.example.ts.net:2222")
        XCTAssertEqual(draft.hostname, "studio.example.ts.net")
        XCTAssertEqual(draft.port, 2222)
        XCTAssertEqual(draft.username, "me")
        XCTAssertEqual(draft.name, "studio")

        draft.enter(address: "ssh -p 2200 you@mac-mini.local")
        XCTAssertEqual(draft.hostname, "mac-mini.local")
        XCTAssertEqual(draft.port, 2200)
        XCTAssertEqual(draft.username, "you")
    }

    func testATypedAddressKeepsAUserNameItDoesNotHold() {
        var draft = MacDraft(username: "me")
        draft.enter(address: "mac-mini.local")
        XCTAssertEqual(draft.username, "me")
        XCTAssertNotNil(draft.host)
    }

    func testAnAddressWithSpacesIsNotAHost() {
        var draft = MacDraft(username: "me")
        draft.enter(address: "my mac")
        XCTAssertFalse(draft.hasAddress)
        XCTAssertNil(draft.host)
    }

    func testTypingClearsThePickedMac() {
        var draft = MacDraft()
        draft.pick(MacFinder.Found(name: "Studio", hostname: "mac-mini.local"))
        draft.enter(address: "studio.example.ts.net")
        XCTAssertNil(draft.pickedName)
    }

    func testAnAddressNeverBecomesAName() {
        XCTAssertEqual(MacDraft.shortName(for: "192.0.2.10"), "Mac")
        XCTAssertEqual(MacDraft.shortName(for: "fe80::1"), "Mac")
        XCTAssertEqual(MacDraft.shortName(for: ""), "Mac")
        XCTAssertEqual(MacDraft.shortName(for: "mac-mini.local"), "mac-mini")
    }

    func testAUserNameOfSpacesIsMissing() {
        var draft = MacDraft(username: "   ")
        draft.enter(address: "mac-mini.local")
        XCTAssertNil(draft.host)
    }

    // MARK: Search sentence

    func testTheSearchShowsOneStateAtATime() {
        let open = CalmAction("Open iOS Settings", role: .plain) {}
        let blocked = MacSearch.state(foundCount: 2, problem: "Turn on Local Network for Kessik in iOS Settings.",
                                      waited: true, openSettings: open)
        XCTAssertEqual(blocked.kind, .offline)
        XCTAssertEqual(blocked.action?.title, "Open iOS Settings")

        let stopped = MacSearch.state(foundCount: 0, problem: "The search stopped: some raw text", waited: false,
                                      openSettings: open)
        XCTAssertEqual(stopped.kind, .error)
        XCTAssertFalse(stopped.sentence.contains("raw"), "a raw error never shows")
        XCTAssertNil(stopped.action)

        XCTAssertEqual(MacSearch.state(foundCount: 1, problem: nil, waited: false, openSettings: open).kind, .ready)
        XCTAssertEqual(MacSearch.state(foundCount: 0, problem: nil, waited: false, openSettings: open).kind, .loading)
        let none = MacSearch.state(foundCount: 0, problem: nil, waited: true, openSettings: open)
        XCTAssertEqual(none.kind, .empty)
        XCTAssertNil(none.action)
    }

    // MARK: Key check

    func testARefusedKeyMeansTheKeyIsNotOnTheMac() {
        let refused = SSHClientError.allAuthenticationOptionsFailed
        XCTAssertEqual(KeyCheck.classify(refused, keyOnly: true), .keyMissing)
        XCTAssertEqual(KeyCheck.classify(refused, keyOnly: false), .refused)
        XCTAssertEqual(KeyCheck.keyMissing.sentence, "The Mac answered, but the key is not on it yet. Tap Add key.")
    }

    func testOtherLoginErrorsMapToOneCalmSentence() {
        XCTAssertEqual(KeyCheck.classify(LoginGate.Failure.canceled, keyOnly: true), .unlockFailed)
        XCTAssertEqual(KeyCheck.classify(TOFUHostKeyValidator.Mismatch(host: "mac-mini.local"), keyOnly: false),
                       .hostKeyChanged)
        XCTAssertEqual(KeyCheck.classify(URLError(.timedOut), keyOnly: false), .noAnswer)
    }

    func testKeyCheckSentencesHoldNoAddressOrRawError() {
        let all: [KeyCheck] = [.works, .keyMissing, .refused, .unlockFailed, .hostKeyChanged, .noAnswer]
        for check in all {
            let text = check.sentence
            XCTAssertFalse(text.contains(".local"), text)
            XCTAssertFalse(text.contains("@"), text)
            XCTAssertNil(text.range(of: #"\d+\.\d+\.\d+\.\d+"#, options: .regularExpression), text)
            XCTAssertFalse(text.lowercased().contains("error"), text)
        }
    }

    // MARK: Guides

    func testSetupGuidesAreStepFlows() {
        XCTAssertEqual(Guide.all.first?.id, "set-up")
        XCTAssertEqual(Guide.setUp.flow, .firstRun)
        XCTAssertEqual(Guide.connectMac.flow, .connect)
        XCTAssertNil(Guide.terminal.flow)
        XCTAssertEqual(Set(Guide.all.map(\.id)).count, Guide.all.count, "guide ids are unique")
    }

    func testTheSetupGuideNeverMentionsTheAssistant() {
        let text = ([Guide.setUp.title, Guide.setUp.summary] + Guide.setUp.steps.flatMap { [$0.title, $0.text] })
            .joined(separator: " ").lowercased()
        XCTAssertFalse(text.contains("assistant"), text)
    }
}
