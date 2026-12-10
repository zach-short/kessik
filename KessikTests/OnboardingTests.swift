import XCTest
import Citadel
import NIOCore
import NIOPosix
import NIOSSH
@testable import Kessik

/// First-run onboarding and the connect step flow (design 7, 6.2 and 6.3). Synthetic data only.
/// This file runs in both test bundles, because onboarding must work in both editions.
@MainActor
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

    private let mac = Host(name: "Mac", hostname: "mac-mini.local", username: "me")

    func testARefusedKeyMeansTheKeyIsNotOnTheMac() {
        let refused = SSHClientError.allAuthenticationOptionsFailed
        XCTAssertEqual(KeyCheck.classify(refused, host: mac, keyOnly: true), .keyMissing)
        XCTAssertEqual(KeyCheck.classify(refused, host: mac, keyOnly: false), .refused)
        XCTAssertEqual(KeyCheck.keyMissing.sentence, "The Mac answered, but the key is not on it yet. Tap Add key.")
    }

    func testOtherLoginErrorsMapToOneCalmSentence() {
        XCTAssertEqual(KeyCheck.classify(LoginGate.Failure.canceled, host: mac, keyOnly: true), .unlockFailed)
        XCTAssertEqual(KeyCheck.classify(TOFUHostKeyValidator.Mismatch(host: "mac-mini.local"), host: mac, keyOnly: false),
                       .hostKeyChanged)
    }

    func testAKeyThePhoneCannotMakeSaysSo() {
        XCTAssertEqual(KeyCheck.classify(KeyCheck.KeyNotMade(), host: mac, keyOnly: false), .keyNotMade)
        XCTAssertTrue(KeyCheck.keyNotMade.sentence.contains("could not make a key"))
    }

    func testAFailedInstallCommandSaysSo() {
        XCTAssertEqual(KeyCheck.classify(KeyCheck.InstallFailed(), host: mac, keyOnly: false), .installFailed)
        XCTAssertTrue(KeyCheck.installFailed.sentence.contains("adding the key failed"))
    }

    func testRemoteLoginOffSaysTurnItOn() {
        let check = KeyCheck.classify(IOError(errnoCode: ECONNREFUSED, reason: "connect"), host: mac, keyOnly: false)
        XCTAssertTrue(check.sentence.contains("Turn on Remote Login"), check.sentence)
        XCTAssertFalse(check.sentence.contains("mac-mini.local"), check.sentence)
    }

    func testANameThatDoesNotResolveSaysNotFound() {
        struct Lookup: Error, CustomStringConvertible { var description = "unknownHost" }
        let check = KeyCheck.classify(Lookup(), host: mac, keyOnly: false)
        XCTAssertTrue(check.sentence.contains("was not found"), check.sentence)
        XCTAssertFalse(check.sentence.contains("mac-mini.local"), check.sentence)
    }

    func testAnUnknownErrorIsOneCalmSentenceWithNoRawText() {
        struct Odd: Error, CustomStringConvertible { var description = "Odd(code: 7, host: mac-mini.local)" }
        let check = KeyCheck.classify(Odd(), host: mac, keyOnly: false)
        XCTAssertFalse(check.sentence.contains("Odd("), check.sentence)
        XCTAssertFalse(check.sentence.contains("mac-mini.local"), check.sentence)
    }

    // MARK: Password and saved Macs

    func testAddingTheKeyNeverSavesThePassword() async {
        let host = Host(name: "Mac", hostname: "onboarding-test.example.ts.net", username: "tester")
        SavedPassword.remove(for: host)
        defer { SavedPassword.remove(for: host) }
        for result in [KeyCheck.works, .keyMissing] {
            let check = await OnboardingFlow.addKey(to: host, typed: "synthetic-password",
                                                    install: { _, _ in }, check: { _ in result })
            XCTAssertEqual(check, result)
            XCTAssertNil(SavedPassword.get(for: host))
        }
    }

    // MARK: A Mac that takes no password

    /// Runs one round of the login delegate and returns its offer or its error.
    private func nextOffer(_ methods: LoginMethods, available: NIOSSHAvailableUserAuthenticationMethods)
        -> Result<NIOSSHUserAuthenticationOffer?, Error> {
        let promise = MultiThreadedEventLoopGroup.singleton.next().makePromise(of: NIOSSHUserAuthenticationOffer?.self)
        methods.nextAuthenticationType(availableMethods: available, nextChallengePromise: promise)
        return Result { try promise.futureResult.wait() }
    }

    func testAMacThatListsNoPasswordLoginSaysPasswordsAreOff() {
        let methods = LoginMethods(username: "tester", key: nil, password: "synthetic-password")
        guard case .failure(let error) = nextOffer(methods, available: .publicKey) else {
            return XCTFail("a Mac with password logins off must not get the password")
        }
        XCTAssertTrue(error is LoginMethods.PasswordsOff, "\(error)")
    }

    func testAMacThatTakesPasswordsGetsThePassword() {
        let methods = LoginMethods(username: "tester", key: nil, password: "synthetic-password")
        guard case .success(let offer?) = nextOffer(methods, available: [.publicKey, .password]),
              case .password = offer.offer else {
            return XCTFail("the password must be offered")
        }
    }

    func testAWrongPasswordIsStillARefusedLogin() {
        let methods = LoginMethods(username: "tester", key: nil, password: "synthetic-password")
        _ = nextOffer(methods, available: [.publicKey, .password])
        guard case .failure(let error) = nextOffer(methods, available: [.publicKey, .password]),
              case SSHClientError.allAuthenticationOptionsFailed = error else {
            return XCTFail("a password the Mac refused is a refused login, not passwords off")
        }
    }

    func testNoPasswordAndNoKeyIsARefusedLogin() {
        let methods = LoginMethods(username: "tester", key: nil, password: nil)
        guard case .failure(let error) = nextOffer(methods, available: .publicKey),
              case SSHClientError.allAuthenticationOptionsFailed = error else {
            return XCTFail("with no password typed, passwords off is not the reason")
        }
    }

    func testPasswordsOffOpensTheByHandStepsInOnboarding() async {
        XCTAssertEqual(KeyCheck.classify(LoginMethods.PasswordsOff(), host: mac, keyOnly: false), .passwordsOff)
        XCTAssertEqual(KeyCheck.classify(LoginMethods.PasswordsOff(), host: mac, keyOnly: true), .keyMissing)
        let check = await OnboardingFlow.addKey(to: mac, typed: "synthetic-password",
                                                install: { _, _ in throw LoginMethods.PasswordsOff() },
                                                check: { _ in .works })
        XCTAssertEqual(check, .passwordsOff)
        XCTAssertTrue(check.sentence.contains("does not take passwords"), check.sentence)
    }

    func testTheByHandStepsNeverSayTapAddKey() {
        XCTAssertEqual(OnboardingFlow.byHandSteps.count, 3)
        XCTAssertFalse(OnboardingFlow.byHandSentence(.keyMissing).contains("Add key"))
        XCTAssertTrue(OnboardingFlow.byHandSentence(.keyMissing).contains("Check key"))
    }

    func testSessionsSaysPasswordsAreOffNotWrongPassword() {
        let text = SSHSession.message(for: LoginMethods.PasswordsOff(), host: mac)
        XCTAssertTrue(text.contains("does not take passwords"), text)
        XCTAssertFalse(text.contains("Check the username and password"), text)
    }

    func testSetupAgainReusesTheSavedMac() {
        let saved = Host(name: "mac-mini", hostname: "mac-mini.local", username: "me")
        let other = Host(name: "studio", hostname: "studio.example.ts.net", username: "me")
        let again = Host(name: "mac-mini", hostname: "mac-mini.local", username: "me")
        XCTAssertEqual(MacDraft.reusing(again, from: [other, saved]).id, saved.id)
        let otherUser = Host(name: "mac-mini", hostname: "mac-mini.local", username: "guest")
        XCTAssertEqual(MacDraft.reusing(otherUser, from: [saved]).id, otherUser.id)
    }

    func testSetupAgainNeverTakesADifferentPortOrAJumpHostMac() {
        let first = Host(name: "mac-mini", hostname: "mac-mini.local", username: "me")
        let second = Host(name: "mac-mini", hostname: "mac-mini.local", port: 2222, username: "me")
        var jumped = Host(name: "mac-mini", hostname: "mac-mini.local", port: 2200, username: "me")
        jumped.jump = JumpHost(hostname: "bastion.example.com", username: "ops")
        let saved = [first, second, jumped]
        let otherPort = Host(name: "mac-mini", hostname: "mac-mini.local", port: 2300, username: "me")
        XCTAssertEqual(MacDraft.reusing(otherPort, from: saved), otherPort)
        let sameAsJumped = Host(name: "mac-mini", hostname: "mac-mini.local", port: 2200, username: "me")
        XCTAssertEqual(MacDraft.reusing(sameAsJumped, from: saved), sameAsJumped)
        let sameAsSecond = Host(name: "mac-mini", hostname: "mac-mini.local", port: 2222, username: "me")
        XCTAssertEqual(MacDraft.reusing(sameAsSecond, from: saved), second)
    }

    func testTheRealInstallPathNeverSavesThePassword() async throws {
        let host = Host(name: "Mac", hostname: "onboarding-install.example.ts.net", username: "tester")
        SavedPassword.remove(for: host)
        defer { SavedPassword.remove(for: host) }
        var sent: String?
        let check = await OnboardingFlow.addKey(to: host, typed: "synthetic-password", install: { host, typed in
            try await OnboardingFlow.installKey(on: host, typed: typed) { _, _, command in sent = command }
        }, check: { _ in .works })
        XCTAssertEqual(check, .works)
        XCTAssertNotNil(sent)
        XCTAssertNil(SavedPassword.get(for: host))
    }

    func testSkippingTheKeyForgetsThePassword() {
        var password = "synthetic-password"
        OnboardingFlow.forgetPassword(&password)
        XCTAssertEqual(password, "")
    }

    func testKeyCheckSentencesHoldNoAddressOrRawError() {
        let all: [KeyCheck] = [.works, .keyMissing, .refused, .passwordsOff, .unlockFailed, .hostKeyChanged,
                               .keyNotMade, .installFailed]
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
