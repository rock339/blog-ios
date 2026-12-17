import AuthenticationServices
import Foundation
import UIKit

struct PasskeyRegistrationResult {
    let credentialID: Data
    let clientDataJSON: Data
    let attestationObject: Data
}

struct PasskeyAssertionResult {
    let credentialID: Data
    let clientDataJSON: Data
    let authenticatorData: Data
    let signature: Data
}

enum PasskeyError: LocalizedError {
    case busy
    case cancelled
    case unsupported
    case missingAttestation

    var errorDescription: String? {
        switch self {
        case .busy: return "通行密钥操作正在进行中，请稍候"
        case .cancelled: return "已取消通行密钥操作"
        case .unsupported: return "系统未返回通行密钥凭据"
        case .missingAttestation: return "未收到完整的注册凭据"
        }
    }
}

/// 封装 ASAuthorizationController，供 SwiftUI 以 async/await 调用原生通行密钥。
@MainActor
final class PasskeyCoordinator: NSObject, ObservableObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var continuation: CheckedContinuation<Any, Error>?
    private var controller: ASAuthorizationController?

    func assert(
        challenge: Data,
        rpID: String,
        allowCredentials: [Data]
    ) async throws -> PasskeyAssertionResult {
        let raw: Any = try await perform {
            let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: rpID)
            let request = provider.createCredentialAssertionRequest(challenge: challenge)
            if !allowCredentials.isEmpty {
                request.allowedCredentials = allowCredentials.map {
                    ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: $0)
                }
            }
            return request
        }
        guard let result = raw as? PasskeyAssertionResult else {
            throw PasskeyError.unsupported
        }
        return result
    }

    func register(
        challenge: Data,
        rpID: String,
        userName: String,
        userID: Data
    ) async throws -> PasskeyRegistrationResult {
        let raw: Any = try await perform {
            let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: rpID)
            return provider.createCredentialRegistrationRequest(
                challenge: challenge,
                name: userName,
                userID: userID
            )
        }
        guard let result = raw as? PasskeyRegistrationResult else {
            throw PasskeyError.unsupported
        }
        return result
    }

    private func perform(_ makeRequest: () -> ASAuthorizationRequest) async throws -> Any {
        guard continuation == nil else {
            throw PasskeyError.busy
        }
        return try await withCheckedThrowingContinuation { cont in
            continuation = cont
            let request = makeRequest()
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            self.controller = controller
            controller.performRequests()
        }
    }

    private func finish(_ result: Result<Any, Error>) {
        guard let cont = continuation else { return }
        continuation = nil
        controller = nil
        switch result {
        case .success(let value):
            cont.resume(returning: value)
        case .failure(let error):
            cont.resume(throwing: error)
        }
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        if let assertion = authorization.credential as? ASAuthorizationPlatformPublicKeyCredentialAssertion {
            let result = PasskeyAssertionResult(
                credentialID: assertion.credentialID,
                clientDataJSON: assertion.rawClientDataJSON,
                authenticatorData: assertion.rawAuthenticatorData,
                signature: assertion.signature
            )
            finish(.success(result))
        } else if let registration = authorization.credential as? ASAuthorizationPlatformPublicKeyCredentialRegistration {
            guard let attestation = registration.rawAttestationObject else {
                finish(.failure(PasskeyError.missingAttestation))
                return
            }
            let result = PasskeyRegistrationResult(
                credentialID: registration.credentialID,
                clientDataJSON: registration.rawClientDataJSON,
                attestationObject: attestation
            )
            finish(.success(result))
        } else {
            finish(.failure(PasskeyError.unsupported))
        }
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        if let authError = error as? ASAuthorizationError, authError.code == .canceled {
            finish(.failure(PasskeyError.cancelled))
        } else {
            finish(.failure(error))
        }
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let keyWindow = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .compactMap { $0.keyWindow }
            .first
        return keyWindow ?? ASPresentationAnchor(frame: .zero)
    }
}

extension PasskeyAssertionResult {
    func credentialPayload() -> WebAuthnCredentialPayload {
        let id = Base64URL.encode(credentialID)
        return WebAuthnCredentialPayload(
            id: id,
            rawID: id,
            type: "public-key",
            response: WebAuthnCredentialResponsePayload(
                clientDataJSON: Base64URL.encode(clientDataJSON),
                attestationObject: nil,
                authenticatorData: Base64URL.encode(authenticatorData),
                signature: Base64URL.encode(signature),
                userHandle: nil
            )
        )
    }
}

extension PasskeyRegistrationResult {
    func credentialPayload() -> WebAuthnCredentialPayload {
        let id = Base64URL.encode(credentialID)
        return WebAuthnCredentialPayload(
            id: id,
            rawID: id,
            type: "public-key",
            response: WebAuthnCredentialResponsePayload(
                clientDataJSON: Base64URL.encode(clientDataJSON),
                attestationObject: Base64URL.encode(attestationObject),
                authenticatorData: nil,
                signature: nil,
                userHandle: nil
            )
        )
    }
}
