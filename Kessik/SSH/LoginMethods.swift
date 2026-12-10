import Foundation
import CryptoKit
import NIOCore
import NIOSSH
import Citadel

/// Offers this phone's key first, then the password, so a Mac that has the key needs no password.
/// A method the Mac does not allow is skipped.
final class LoginMethods: NIOSSHClientUserAuthenticationDelegate {
    /// Every offer failed, and the password was skipped because the Mac does not list password
    /// logins (`PasswordAuthentication no` in its sshd settings). A wrong password is a different
    /// error, `SSHClientError.allAuthenticationOptionsFailed`.
    struct PasswordsOff: Error, Equatable {}

    private let username: String
    private var offers: [NIOSSHUserAuthenticationOffer.Offer] = []
    /// True once a password offer was skipped because the Mac did not list password logins.
    private var skippedPassword = false

    init(username: String, key: DeviceKey.Key?, password: String?,
         enclaveKey: SecureEnclave.P256.Signing.PrivateKey? = nil) {
        self.username = username
        if let enclaveKey {
            offers.append(.privateKey(.init(privateKey: NIOSSHPrivateKey(secureEnclaveP256Key: enclaveKey))))
        }
        if let key {
            offers.append(.privateKey(.init(privateKey: key.sshKey)))
        }
        if let password, !password.isEmpty {
            offers.append(.password(.init(password: password)))
        }
    }

    func nextAuthenticationType(
        availableMethods: NIOSSHAvailableUserAuthenticationMethods,
        nextChallengePromise: EventLoopPromise<NIOSSHUserAuthenticationOffer?>
    ) {
        while !offers.isEmpty {
            let offer = offers.removeFirst()
            switch offer {
            case .privateKey where availableMethods.contains(.publicKey),
                 .password where availableMethods.contains(.password):
                nextChallengePromise.succeed(NIOSSHUserAuthenticationOffer(username: username, serviceName: "", offer: offer))
                return
            case .password:
                skippedPassword = true
            default:
                continue
            }
        }
        nextChallengePromise.fail(skippedPassword ? PasswordsOff() : SSHClientError.allAuthenticationOptionsFailed)
    }
}
