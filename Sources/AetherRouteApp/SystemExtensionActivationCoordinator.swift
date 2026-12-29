import Foundation
import AetherRouteKit
import OSLog
@preconcurrency import SystemExtensions

@MainActor
protocol SystemExtensionActivating: AnyObject {
    func activate(
        identifier: String,
        onApprovalRequired: @escaping @MainActor @Sendable () -> Void
    ) async throws

    func upgradeEnabledIfOutdated(identifier: String) async
    func cancelPendingActivation()
    func recheckPendingApprovalNow() async
}

extension SystemExtensionActivating {
    func upgradeEnabledIfOutdated(identifier: String) async {}
    func cancelPendingActivation() {}
    func recheckPendingApprovalNow() async {}
}

@MainActor
final class SystemExtensionActivationCoordinator: NSObject,
    SystemExtensionActivating,
    OSSystemExtensionRequestDelegate
{
    private struct PendingActivation {
        let identifier: String
        let continuation: CheckedContinuation<Void, Error>
        let onApprovalRequired: @MainActor @Sendable () -> Void
        let expectedVersion: SystemExtensionActivationPolicy.Version?
        let isSilentSiblingUpgrade: Bool
    }

    private var pendingActivation: PendingActivation?
    private var submittedRequest: OSSystemExtensionRequest?
    private var isCheckingProperties = false
    private var propertiesTimeout: Task<Void, Never>?
    private var activeObserver: NSObjectProtocol?
    private var activatedIdentifiers: Set<String> = []
    private let submitRequest: @MainActor (OSSystemExtensionRequest) -> Void
    private let bundledVersion: @MainActor (String) -> SystemExtensionActivationPolicy.Version?
    private let propertiesTimeoutDuration: Duration
    private static let logger = AppLog.logger(category: AppLog.Category.appActivation)

    init(
        submitRequest: @escaping @MainActor (OSSystemExtensionRequest) -> Void = {
            OSSystemExtensionManager.shared.submitRequest($0)
        },
        bundledVersion: @escaping @MainActor (String) -> SystemExtensionActivationPolicy.Version? = {
            SystemExtensionActivationCoordinator.bundledExtensionVersion(identifier: $0)
        },
        propertiesTimeoutDuration: Duration = .seconds(2)
    ) {
        self.submitRequest = submitRequest
        self.bundledVersion = bundledVersion
        self.propertiesTimeoutDuration = propertiesTimeoutDuration
        super.init()
    }

    func activate(
        identifier: String,
        onApprovalRequired: @escaping @MainActor @Sendable () -> Void
    ) async throws {
        if activatedIdentifiers.contains(identifier) {
            Self.logger.info("stage=activation cached identifier=\(identifier, privacy: .public)")
            return
        }
        if let pending = pendingActivation, pending.isSilentSiblingUpgrade {
            Self.logger.info("stage=activation preemptingSilentSiblingUpgrade sibling=\(pending.identifier, privacy: .public) target=\(identifier, privacy: .public)")
            finish(.success(()), recordActivated: false)
        }
        guard pendingActivation == nil else {
            throw SystemExtensionActivationError.requestAlreadyInProgress
        }

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                pendingActivation = PendingActivation(
                    identifier: identifier,
                    continuation: continuation,
                    onApprovalRequired: onApprovalRequired,
                    expectedVersion: bundledVersion(identifier),
                    isSilentSiblingUpgrade: false
                )
                guard pendingActivation?.expectedVersion != nil else {
                    submitActivation()
                    return
                }
                // In System Extension developer mode macOS calls the replacement
                // delegate even for identical versions. Query first so an ordinary
                // app restart cannot replace a healthy extension and leave another
                // copy waiting for removal after reboot.
                let request = OSSystemExtensionRequest.propertiesRequest(
                    forExtensionWithIdentifier: identifier,
                    queue: .main
                )
                isCheckingProperties = true
                propertiesTimeout = Task { @MainActor [weak self] in
                    guard let self else { return }
                    do {
                        try await Task.sleep(for: propertiesTimeoutDuration)
                    } catch { return }
                    guard submittedRequest === request, isCheckingProperties else {
                        return
                    }
                    Self.logger.info("stage=properties timeout; falling back to activation")
                    submitActivation()
                }
                submit(request)
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.cancelPendingActivation()
            }
        }
    }

    /// Silently upgrades an already-enabled sibling network extension when the app bundle carries
    /// a newer build, without prompting or touching disabled/absent extensions.
    func upgradeEnabledIfOutdated(identifier: String) async {
        guard !activatedIdentifiers.contains(identifier),
              pendingActivation == nil,
              let expectedVersion = bundledVersion(identifier) else {
            return
        }
        try? await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            pendingActivation = PendingActivation(
                identifier: identifier,
                continuation: continuation,
                onApprovalRequired: {},
                expectedVersion: expectedVersion,
                isSilentSiblingUpgrade: true
            )
            let request = OSSystemExtensionRequest.propertiesRequest(
                forExtensionWithIdentifier: identifier,
                queue: .main
            )
            isCheckingProperties = true
            propertiesTimeout = Task { @MainActor [weak self] in
                guard let self else { return }
                do {
                    try await Task.sleep(for: propertiesTimeoutDuration)
                } catch { return }
                guard submittedRequest === request, isCheckingProperties else {
                    return
                }
                Self.logger.info("stage=siblingUpgrade properties timeout; skipping silent upgrade identifier=\(identifier, privacy: .public)")
                finish(.success(()), recordActivated: false)
            }
            submit(request)
        }
    }

    nonisolated func request(
        _ request: OSSystemExtensionRequest,
        foundProperties properties: [OSSystemExtensionProperties]
    ) {
        let installations = properties.map {
            SystemExtensionActivationPolicy.Installation(
                version: .init(
                    identifier: $0.bundleIdentifier,
                    build: $0.bundleVersion,
                    release: $0.bundleShortVersion
                ),
                isEnabled: $0.isEnabled,
                isAwaitingUserApproval: $0.isAwaitingUserApproval,
                isUninstalling: $0.isUninstalling
            )
        }
        Task { @MainActor [weak self] in
            guard let self, submittedRequest === request,
                  isCheckingProperties,
                  let pending = pendingActivation,
                  let expected = pending.expectedVersion else { return }
            if pending.isSilentSiblingUpgrade {
                if SystemExtensionActivationPolicy.canReuse(
                    expected: expected,
                    installations: installations
                ) {
                    Self.logger.info("stage=siblingUpgrade reuse identifier=\(expected.identifier, privacy: .public) build=\(expected.build, privacy: .public)")
                    finish(.success(()))
                } else if SystemExtensionActivationPolicy.shouldSilentlyUpgradeSibling(
                    expected: expected,
                    installations: installations
                ) {
                    Self.logger.notice("stage=siblingUpgrade upgradingOutdatedEnabled identifier=\(expected.identifier, privacy: .public) build=\(expected.build, privacy: .public)")
                    submitActivation()
                } else {
                    Self.logger.info("stage=siblingUpgrade skipped reason=notEnabledOrAwaitingApproval identifier=\(expected.identifier, privacy: .public)")
                    finish(.success(()), recordActivated: false)
                }
                return
            }
            if SystemExtensionActivationPolicy.canReuse(
                expected: expected,
                installations: installations
            ) {
                Self.logger.info("stage=activation reuse identifier=\(expected.identifier, privacy: .public) build=\(expected.build, privacy: .public)")
                finish(.success(()))
            } else if SystemExtensionActivationPolicy.requiresRebootBeforeReinstall(
                expected: expected,
                installations: installations
            ) {
                Self.logger.notice("stage=activation rebootRequiredBeforeReinstall identifier=\(expected.identifier, privacy: .public) build=\(expected.build, privacy: .public)")
                finish(.failure(SystemExtensionActivationError.rebootRequired))
            } else {
                submitActivation()
            }
        }
    }

    nonisolated func request(
        _ request: OSSystemExtensionRequest,
        actionForReplacingExtension existing: OSSystemExtensionProperties,
        withExtension ext: OSSystemExtensionProperties
    ) -> OSSystemExtensionRequest.ReplacementAction {
        .replace
    }

    nonisolated func requestNeedsUserApproval(
        _ request: OSSystemExtensionRequest
    ) {
        Task { @MainActor [weak self] in
            guard let self,
                  submittedRequest === request, !isCheckingProperties else {
                return
            }
            if pendingActivation?.isSilentSiblingUpgrade == true {
                Self.logger.notice("stage=siblingUpgrade aborted reason=userApprovalRequested")
                finish(.success(()), recordActivated: false)
                return
            }
            installActiveRecheckObserverIfNeeded()
            pendingActivation?.onApprovalRequired()
        }
    }

    func cancelPendingActivation() {
        finish(.failure(CancellationError()), recordActivated: false)
    }

    func recheckPendingApprovalNow() async {
        await recheckAfterAppBecameActive()
    }

    private func installActiveRecheckObserverIfNeeded() {
        guard activeObserver == nil else { return }
        activeObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name("NSApplicationDidBecomeActiveNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.recheckAfterAppBecameActive()
            }
        }
    }

    private func recheckAfterAppBecameActive() async {
        guard let pending = pendingActivation, !isCheckingProperties else { return }
        let probe = await SystemExtensionStatusProbe.probe(
            identifier: pending.identifier,
            timeout: .seconds(2)
        )
        guard pendingActivation?.identifier == pending.identifier, !isCheckingProperties else {
            return
        }
        switch probe {
        case .enabled(isCurrentBuild: true):
            Self.logger.info("stage=activation activeRecheck enabled identifier=\(pending.identifier, privacy: .public)")
            finish(.success(()))
        case .rebootRequired:
            Self.logger.notice("stage=activation activeRecheck rebootRequired identifier=\(pending.identifier, privacy: .public)")
            finish(.failure(SystemExtensionActivationError.rebootRequired))
        default:
            break
        }
    }

    nonisolated func request(
        _ request: OSSystemExtensionRequest,
        didFinishWithResult result: OSSystemExtensionRequest.Result
    ) {
        Task { @MainActor [weak self] in
            guard let self,
                  submittedRequest === request else {
                return
            }
            guard !isCheckingProperties else {
                if pendingActivation?.isSilentSiblingUpgrade == true {
                    finish(.success(()), recordActivated: false)
                } else {
                    submitActivation()
                }
                return
            }
            switch result {
            case .completed:
                finish(.success(()))
            case .willCompleteAfterReboot:
                finish(.failure(SystemExtensionActivationError.rebootRequired))
            @unknown default:
                finish(.failure(SystemExtensionActivationError.unknownResult))
            }
        }
    }

    nonisolated func request(
        _ request: OSSystemExtensionRequest,
        didFailWithError error: Error
    ) {
        Task { @MainActor [weak self] in
            guard let self,
                  submittedRequest === request else {
                return
            }
            guard !isCheckingProperties else {
                if pendingActivation?.isSilentSiblingUpgrade == true {
                    Self.logger.info("stage=siblingUpgrade properties failed; skipping silent upgrade")
                    finish(.success(()), recordActivated: false)
                } else {
                    Self.logger.info("stage=properties failed; falling back to activation")
                    submitActivation()
                }
                return
            }
            finish(.failure(SystemExtensionActivationError.framework(error)))
        }
    }

    private func finish(_ result: Result<Void, Error>, recordActivated: Bool = true) {
        guard let pendingActivation else { return }
        if case .success = result, recordActivated {
            activatedIdentifiers.insert(pendingActivation.identifier)
        }
        self.pendingActivation = nil
        if let activeObserver {
            NotificationCenter.default.removeObserver(activeObserver)
            self.activeObserver = nil
        }
        propertiesTimeout?.cancel()
        propertiesTimeout = nil
        isCheckingProperties = false
        submittedRequest?.delegate = nil
        submittedRequest = nil
        pendingActivation.continuation.resume(with: result)
    }

    private func submitActivation() {
        guard let pendingActivation else { return }
        propertiesTimeout?.cancel()
        propertiesTimeout = nil
        isCheckingProperties = false
        let request = OSSystemExtensionRequest.activationRequest(
            forExtensionWithIdentifier: pendingActivation.identifier,
            queue: .main
        )
        Self.logger.info("stage=activation submit identifier=\(pendingActivation.identifier, privacy: .public)")
        submit(request)
    }

    private func submit(_ request: OSSystemExtensionRequest) {
        submittedRequest?.delegate = nil
        submittedRequest = request
        request.delegate = self
        submitRequest(request)
    }

    nonisolated private static func bundledExtensionVersion(
        identifier: String
    ) -> SystemExtensionActivationPolicy.Version? {
        let url = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Library/SystemExtensions")
            .appendingPathComponent("\(identifier).systemextension")
        guard let bundle = Bundle(url: url),
              bundle.bundleIdentifier == identifier,
              let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
              let release = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              !build.isEmpty, !release.isEmpty else { return nil }
        return .init(identifier: identifier, build: build, release: release)
    }
}

enum SystemExtensionActivationError: LocalizedError {
    case requestAlreadyInProgress
    case rebootRequired
    case unknownResult
    case framework(Error)

    var errorDescription: String? {
        switch self {
        case .requestAlreadyInProgress:
            AppLocalization.string(
                "The network extension installation is already in progress."
            )
        case .rebootRequired:
            AppLocalization.string(
                "The network extension was installed and will be available after this Mac restarts."
            )
        case .unknownResult:
            AppLocalization.string(
                "The network extension returned an unknown installation result."
            )
        case let .framework(error):
            Self.frameworkErrorDescription(error)
        }
    }

    /// False when the user cannot fix the failure by trying again: the
    /// system or an organisation's policy forbids the extension, or this copy
    /// of the app is damaged or unsigned.
    var isRetryable: Bool {
        guard case let .framework(error) = self else {
            return self != .rebootRequired
        }
        let nsError = error as NSError
        guard nsError.domain == OSSystemExtensionErrorDomain,
              let code = OSSystemExtensionError.Code(rawValue: nsError.code)
        else { return true }
        switch code {
        case .forbiddenBySystemPolicy, .authorizationRequired, .missingEntitlement,
             .codeSignatureInvalid, .validationFailed, .unsupportedParentBundleLocation,
             .extensionNotFound, .extensionMissingIdentifier,
             .duplicateExtensionIdentifer, .unknownExtensionCategory:
            return false
        default:
            return true
        }
    }

    private static func frameworkErrorDescription(_ error: Error) -> String {
        let nsError = error as NSError
        guard nsError.domain == OSSystemExtensionErrorDomain,
              let code = OSSystemExtensionError.Code(rawValue: nsError.code)
        else {
            return AppLocalization.string(
                "The network extension could not be installed. Retry once, then open Diagnostics if the problem continues."
            )
        }

        switch code {
        case .unsupportedParentBundleLocation:
            return AppLocalization.string(
                "Move AetherRoute to the Applications folder, reopen it, and try again."
            )
        case .codeSignatureInvalid, .validationFailed:
            return AppLocalization.string(
                "This copy of AetherRoute is damaged or incorrectly signed. Download a fresh official copy and try again."
            )
        case .extensionNotFound, .extensionMissingIdentifier,
             .duplicateExtensionIdentifer, .unknownExtensionCategory:
            return AppLocalization.string(
                "This AetherRoute package is incomplete. Download a fresh official copy and try again."
            )
        case .missingEntitlement:
            return AppLocalization.string(
                "This build does not have the required Network Extension permission. Install the signed official release."
            )
        case .forbiddenBySystemPolicy, .authorizationRequired:
            return AppLocalization.string(
                "macOS or your organization blocked this network extension. Review Network Extensions in System Settings or contact your administrator."
            )
        case .requestCanceled:
            return AppLocalization.string(
                "Network extension installation was canceled. Retry when you are ready."
            )
        case .requestSuperseded:
            return AppLocalization.string(
                "Another network extension request is already pending. Wait a moment, then try again."
            )
        case .unknown:
            return AppLocalization.string(
                "The network extension could not be installed. Retry once, then open Diagnostics if the problem continues."
            )
        @unknown default:
            return AppLocalization.string(
                "The network extension could not be installed. Retry once, then open Diagnostics if the problem continues."
            )
        }
    }
}

extension SystemExtensionActivationError: Equatable {
    static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case (.requestAlreadyInProgress, .requestAlreadyInProgress),
             (.rebootRequired, .rebootRequired),
             (.unknownResult, .unknownResult):
            true
        case let (.framework(l), .framework(r)):
            (l as NSError) == (r as NSError)
        default:
            false
        }
    }
}

/// Reads an extension's installation state without submitting an
/// activation, so it never prompts the user. First-run setup uses it to show
/// what is already granted before the user starts.
@MainActor
final class SystemExtensionStatusProbe: NSObject, OSSystemExtensionRequestDelegate {
    private var continuation: CheckedContinuation<NetworkExtensionProbe, Never>?
    private var request: OSSystemExtensionRequest?
    private var timeoutTask: Task<Void, Never>?
    private let identifier: String

    private init(identifier: String) {
        self.identifier = identifier
    }

    static func probe(identifier: String, timeout: Duration = .seconds(3)) async -> NetworkExtensionProbe {
        let probe = SystemExtensionStatusProbe(identifier: identifier)
        return await probe.run(timeout: timeout)
    }

    private func run(timeout: Duration) async -> NetworkExtensionProbe {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            let request = OSSystemExtensionRequest.propertiesRequest(
                forExtensionWithIdentifier: identifier,
                queue: .main
            )
            request.delegate = self
            self.request = request
            OSSystemExtensionManager.shared.submitRequest(request)
            let task = Task { @MainActor [weak self] in
                try? await Task.sleep(for: timeout)
                guard !Task.isCancelled else { return }
                self?.finish(.unknown)
            }
            if self.continuation == nil {
                task.cancel()
            } else {
                timeoutTask = task
            }
        }
    }

    private func finish(_ result: NetworkExtensionProbe) {
        timeoutTask?.cancel()
        timeoutTask = nil
        guard let continuation else { return }
        self.continuation = nil
        request?.delegate = nil
        request = nil
        continuation.resume(returning: result)
    }

    nonisolated func request(
        _ request: OSSystemExtensionRequest,
        foundProperties properties: [OSSystemExtensionProperties]
    ) {
        let expectedBuild = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Library/SystemExtensions")
            .appendingPathComponent("\(request.identifier).systemextension")
        let bundle = Bundle(url: expectedBuild)
        let build = bundle?.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        let release = bundle?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let expectedVersion: SystemExtensionActivationPolicy.Version? =
            if let build, let release, !build.isEmpty, !release.isEmpty {
                .init(identifier: request.identifier, build: build, release: release)
            } else {
                nil
            }
        let installations = properties.map {
            SystemExtensionActivationPolicy.Installation(
                version: .init(
                    identifier: $0.bundleIdentifier,
                    build: $0.bundleVersion,
                    release: $0.bundleShortVersion
                ),
                isEnabled: $0.isEnabled,
                isAwaitingUserApproval: $0.isAwaitingUserApproval,
                isUninstalling: $0.isUninstalling
            )
        }
        let live = properties.filter { !$0.isUninstalling }
        let active = live.filter { $0.isEnabled && !$0.isAwaitingUserApproval }
        let result: NetworkExtensionProbe
        if !active.isEmpty {
            // Without a bundled copy to compare against, any enabled build
            // counts as current.
            let isCurrent = build.map { build in
                active.contains { $0.bundleVersion == build }
            } ?? true
            result = .enabled(isCurrentBuild: isCurrent)
        } else if let expectedVersion,
                  SystemExtensionActivationPolicy.requiresRebootBeforeReinstall(
                      expected: expectedVersion,
                      installations: installations
                  ) {
            result = .rebootRequired
        } else if live.contains(where: \.isAwaitingUserApproval) {
            result = .awaitingApproval
        } else if !properties.isEmpty && live.isEmpty {
            result = .uninstalling
        } else {
            result = .notInstalled
        }
        Task { @MainActor in self.finish(result) }
    }

    nonisolated func request(
        _ request: OSSystemExtensionRequest,
        actionForReplacingExtension existing: OSSystemExtensionProperties,
        withExtension ext: OSSystemExtensionProperties
    ) -> OSSystemExtensionRequest.ReplacementAction {
        .cancel
    }

    nonisolated func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {}

    nonisolated func request(
        _ request: OSSystemExtensionRequest,
        didFinishWithResult result: OSSystemExtensionRequest.Result
    ) {}

    nonisolated func request(
        _ request: OSSystemExtensionRequest,
        didFailWithError error: Error
    ) {
        Task { @MainActor in self.finish(.unknown) }
    }
}
