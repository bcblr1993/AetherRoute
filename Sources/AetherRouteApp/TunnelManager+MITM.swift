import AetherRouteKit
import AppKit
import Foundation
import UniformTypeIdentifiers

/// Thread-safe cache holding ONLY the public MITM Root CA certificate bytes
/// (DER-encoded, never private keys) so `LANProxyServerController.caCertificateProvider`
/// can serve `/ca.crt`, `/ca.pem`, and `/cert` on `serverQueue` without blocking on Keychain.
final class MITMPublicCertificateCache: @unchecked Sendable {
    private let lock = NSLock()
    private var cachedDER: Data?

    func update(publicCertificateDER: Data?) {
        lock.withLock {
            cachedDER = publicCertificateDER
        }
    }

    func publicCertificateDER() -> Data? {
        lock.withLock { cachedDER }
    }
}

extension TunnelManager {
    func loadMITMCertificateFingerprintIfNeeded() {
        guard !isUIReviewMode else { return }
        let authority = mitmCertificateAuthority
        let certCache = mitmPublicCertificateCache
        Task { @MainActor [weak self] in
            let loaded: (fingerprint: String, der: Data)? = await Task.detached(priority: .utility) {
                guard let bundle = try? authority.loadIfPresent() else { return nil }
                return (bundle.sha256Fingerprint, bundle.certificateDER)
            }.value
            certCache.update(publicCertificateDER: loaded?.der)
            guard let self else { return }
            self.mitmCAFingerprint = loaded?.fingerprint
        }
    }

    func checkMITMRootCATrust() async -> Bool {
        guard !isUIReviewMode else { return false }
        let authority = mitmCertificateAuthority
        return await Task.detached(priority: .utility) {
            authority.isRootCATrusted()
        }.value
    }

    func openKeychainAccess() {
        let preferredURL = NSWorkspace.shared.urlForApplication(
            withBundleIdentifier: "com.apple.keychainaccess"
        ) ?? URL(fileURLWithPath: "/System/Applications/Utilities/Keychain Access.app")
        NSWorkspace.shared.open(preferredURL)
    }

    func handleMITMStateTransition(to newState: State) {
        guard !isUIReviewMode, !isApplicationTerminating else { return }
        if newState == .connected {
            guard mitmConfiguration.isEnabled else { return }
            syncMITMConfigToProvider()
        } else {
            mitmSyncTask?.cancel()
            mitmSyncTask = nil
        }
    }

    func syncMITMConfigToProvider() {
        guard !isUIReviewMode, !isApplicationTerminating else { return }
        guard state == .connected else { return }

        mitmSyncTask?.cancel()
        let config = mitmConfiguration
        let authority = mitmCertificateAuthority
        let certCache = mitmPublicCertificateCache

        mitmSyncTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let prepared: (fingerprint: String?, certDER: Data?, payloadData: Data) = try await Task.detached(
                    priority: .userInitiated
                ) {
                    let certPEM: String
                    let keyPEM: String
                    let fingerprint: String?
                    let certDER: Data?
                    if config.isEnabled {
                        let bundle = try authority.loadOrCreateCA()
                        certPEM = bundle.certificatePEM
                        keyPEM = bundle.privateKeyPKCS8PEM
                        fingerprint = bundle.sha256Fingerprint
                        certDER = bundle.certificateDER
                    } else {
                        certPEM = ""
                        keyPEM = ""
                        fingerprint = nil
                        certDER = nil
                    }
                    let payloadData = try config.corePayloadData(
                        caCertPEM: certPEM,
                        caKeyPEM: keyPEM
                    )
                    return (fingerprint, certDER, payloadData)
                }.value

                try Task.checkCancellation()
                guard self.state == .connected else { return }

                if let certDER = prepared.certDER {
                    certCache.update(publicCertificateDER: certDER)
                }
                if let fingerprint = prepared.fingerprint {
                    self.mitmCAFingerprint = fingerprint
                }

                let client = self.makeProxySelectionProviderClient()
                try await client.setMITMConfig(prepared.payloadData)

                if self.mitmMessageIsError {
                    self.mitmMessage = nil
                    self.mitmMessageIsError = false
                }
            } catch is CancellationError {
                return
            } catch {
                guard self.state == .connected else { return }
                self.mitmMessage = self.localizedMITMError(error)
                self.mitmMessageIsError = true
            }
        }
    }

    func setMITMEnabled(_ enabled: Bool) {
        let wasEnabled = mitmConfiguration.isEnabled
        guard updateMITMConfiguration({ config in
            config.isEnabled = enabled
        }) else {
            return
        }

        if enabled && !isUIReviewMode && mitmCAFingerprint == nil {
            Task { @MainActor [weak self] in
                await self?.ensureMITMCA()
                self?.syncMITMConfigToProvider()
            }
        } else if enabled || wasEnabled {
            syncMITMConfigToProvider()
        }
    }

    func ensureMITMCA() async {
        guard !isUIReviewMode else { return }
        let authority = mitmCertificateAuthority
        let certCache = mitmPublicCertificateCache
        do {
            let loaded = try await Task.detached(priority: .userInitiated) {
                let bundle = try authority.loadOrCreateCA()
                return (fingerprint: bundle.sha256Fingerprint, der: bundle.certificateDER)
            }.value
            certCache.update(publicCertificateDER: loaded.der)
            mitmCAFingerprint = loaded.fingerprint
            if mitmMessageIsError {
                mitmMessage = nil
                mitmMessageIsError = false
            }
        } catch {
            mitmMessage = localizedMITMError(error)
            mitmMessageIsError = true
        }
    }

    func regenerateMITMCA() async {
        guard !isUIReviewMode else { return }
        let authority = mitmCertificateAuthority
        let certCache = mitmPublicCertificateCache
        do {
            let loaded = try await Task.detached(priority: .userInitiated) {
                let bundle = try authority.regenerateCA()
                return (fingerprint: bundle.sha256Fingerprint, der: bundle.certificateDER)
            }.value
            certCache.update(publicCertificateDER: loaded.der)
            mitmCAFingerprint = loaded.fingerprint
            mitmMessage = AppLocalization.string("Generated a new MITM Root CA certificate.")
            mitmMessageIsError = false
            if mitmConfiguration.isEnabled {
                syncMITMConfigToProvider()
            }
        } catch {
            mitmMessage = localizedMITMError(error)
            mitmMessageIsError = true
        }
    }

    @discardableResult
    func copyMITMCAFingerprint() -> Bool {
        guard let fingerprint = mitmCAFingerprint, !fingerprint.isEmpty else { return false }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(fingerprint, forType: .string)
        mitmMessage = AppLocalization.string("Root CA certificate SHA-256 fingerprint copied to clipboard.")
        mitmMessageIsError = false
        return true
    }

    func exportMITMCACertificatePEM() async {
        guard !isUIReviewMode else { return }
        let authority = mitmCertificateAuthority
        let bundle: MITMRootCertificateBundle
        do {
            bundle = try await Task.detached(priority: .userInitiated) {
                try authority.loadOrCreateCA()
            }.value
            mitmPublicCertificateCache.update(publicCertificateDER: bundle.certificateDER)
            mitmCAFingerprint = bundle.sha256Fingerprint
        } catch {
            mitmMessage = localizedMITMError(error)
            mitmMessageIsError = true
            return
        }

        let panel = NSSavePanel()
        panel.title = AppLocalization.string("AetherRoute MITM Root CA")
        panel.message = AppLocalization.string(
            "Choose a location to save the MITM Root CA certificate (PEM). Double-click the saved file to add it to Keychain Access and mark it Trusted for SSL."
        )
        panel.nameFieldStringValue = "AetherRoute-MITM-Root-CA.pem"
        if let pemType = UTType(filenameExtension: "pem") {
            panel.allowedContentTypes = [pemType, .x509Certificate]
        } else {
            panel.allowedContentTypes = [.x509Certificate]
        }

        let response = await panel.begin()
        guard response == .OK, let destinationURL = panel.url else { return }

        do {
            // Only the public CA certificate PEM is exported; the private key
            // remains inside the local macOS Keychain.
            try bundle.certificatePEM.write(to: destinationURL, atomically: true, encoding: .utf8)
            mitmMessage = AppLocalization.string("Exported MITM Root CA certificate.")
            mitmMessageIsError = false
        } catch {
            mitmMessage = AppLocalization.format(
                "Failed to export MITM Root CA certificate: %@",
                error.localizedDescription
            )
            mitmMessageIsError = true
        }
    }

    @discardableResult
    func addMITMHostPattern(_ rawPattern: String) -> Bool {
        let trimmed = rawPattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
            mitmMessage = AppLocalization.string("Enter a valid host pattern (for example, *.example.com).")
            mitmMessageIsError = true
            return false
        }
        guard !mitmConfiguration.hostPatterns.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) else {
            mitmMessage = nil
            mitmMessageIsError = false
            return true
        }
        let saved = updateMITMConfiguration { config in
            config.hostPatterns.append(trimmed)
        }
        if saved, mitmConfiguration.isEnabled {
            syncMITMConfigToProvider()
        }
        return saved
    }

    func removeMITMHostPattern(_ pattern: String) {
        guard updateMITMConfiguration({ config in
            config.hostPatterns.removeAll { $0 == pattern }
        }) else {
            return
        }
        if mitmConfiguration.isEnabled {
            syncMITMConfigToProvider()
        }
    }

    @discardableResult
    func addMITMBypassHost(_ rawPattern: String) -> Bool {
        let trimmed = rawPattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
            mitmMessage = AppLocalization.string("Enter a valid host pattern (for example, *.example.com).")
            mitmMessageIsError = true
            return false
        }
        guard !mitmConfiguration.bypassHosts.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) else {
            mitmMessage = nil
            mitmMessageIsError = false
            return true
        }
        let saved = updateMITMConfiguration { config in
            config.bypassHosts.append(trimmed)
        }
        if saved, mitmConfiguration.isEnabled {
            syncMITMConfigToProvider()
        }
        return saved
    }

    func removeMITMBypassHost(_ pattern: String) {
        guard updateMITMConfiguration({ config in
            config.bypassHosts.removeAll { $0 == pattern }
        }) else {
            return
        }
        if mitmConfiguration.isEnabled {
            syncMITMConfigToProvider()
        }
    }

    func resetMITMBypassHostsToDefault() {
        guard updateMITMConfiguration({ config in
            config.bypassHosts = MITMConfiguration.defaultBypassHosts
        }) else {
            return
        }
        if mitmConfiguration.isEnabled {
            syncMITMConfigToProvider()
        }
    }

    @discardableResult
    func addMITMURLRewriteRule(
        pattern: String,
        replacement: String,
        mode: MITMURLRewriteMode
    ) -> Bool {
        let trimmedPattern = pattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPattern.isEmpty else {
            mitmMessage = AppLocalization.string("Enter a regex URL pattern.")
            mitmMessageIsError = true
            return false
        }
        let rule = MITMURLRewriteRule(
            pattern: trimmedPattern,
            replacement: replacement,
            mode: mode,
            isEnabled: true
        )
        let saved = updateMITMConfiguration { config in
            config.urlRewrites.append(rule)
        }
        if saved, mitmConfiguration.isEnabled {
            syncMITMConfigToProvider()
        }
        return saved
    }

    @discardableResult
    func updateMITMURLRewriteRule(
        id: UUID,
        pattern: String,
        replacement: String,
        mode: MITMURLRewriteMode
    ) -> Bool {
        let trimmedPattern = pattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPattern.isEmpty else {
            mitmMessage = AppLocalization.string("Enter a regex URL pattern.")
            mitmMessageIsError = true
            return false
        }
        var didUpdate = false
        let saved = updateMITMConfiguration { config in
            guard let idx = config.urlRewrites.firstIndex(where: { $0.id == id }) else { return }
            config.urlRewrites[idx].pattern = trimmedPattern
            config.urlRewrites[idx].replacement = replacement
            config.urlRewrites[idx].mode = mode
            didUpdate = true
        }
        if saved && didUpdate && mitmConfiguration.isEnabled {
            syncMITMConfigToProvider()
        }
        return saved && didUpdate
    }

    func toggleMITMURLRewriteRule(id: UUID) {
        guard updateMITMConfiguration({ config in
            guard let idx = config.urlRewrites.firstIndex(where: { $0.id == id }) else { return }
            config.urlRewrites[idx].isEnabled.toggle()
        }) else {
            return
        }
        if mitmConfiguration.isEnabled {
            syncMITMConfigToProvider()
        }
    }

    func removeMITMURLRewriteRule(id: UUID) {
        guard updateMITMConfiguration({ config in
            config.urlRewrites.removeAll { $0.id == id }
        }) else {
            return
        }
        if mitmConfiguration.isEnabled {
            syncMITMConfigToProvider()
        }
    }

    @discardableResult
    func addMITMHeaderBodyRewriteRule(
        scope: MITMRewriteScope,
        urlPattern: String,
        headerName: String?,
        pattern: String,
        replacement: String
    ) -> Bool {
        let trimmedURL = urlPattern.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPattern = pattern.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedHeader = headerName?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty, !trimmedPattern.isEmpty else {
            mitmMessage = AppLocalization.string("Enter a regex URL pattern.")
            mitmMessageIsError = true
            return false
        }
        if scope == .requestHeader || scope == .responseHeader {
            guard let trimmedHeader, !trimmedHeader.isEmpty else {
                mitmMessage = AppLocalization.string("Enter a valid header name.")
                mitmMessageIsError = true
                return false
            }
        }
        let rule = MITMHeaderBodyRewriteRule(
            scope: scope,
            urlPattern: trimmedURL,
            headerName: (scope == .requestHeader || scope == .responseHeader) ? trimmedHeader : nil,
            pattern: trimmedPattern,
            replacement: replacement,
            isEnabled: true
        )
        let saved = updateMITMConfiguration { config in
            config.headerBodyRewrites.append(rule)
        }
        if saved, mitmConfiguration.isEnabled {
            syncMITMConfigToProvider()
        }
        return saved
    }

    @discardableResult
    func updateMITMHeaderBodyRewriteRule(
        id: UUID,
        scope: MITMRewriteScope,
        urlPattern: String,
        headerName: String?,
        pattern: String,
        replacement: String
    ) -> Bool {
        let trimmedURL = urlPattern.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPattern = pattern.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedHeader = headerName?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty, !trimmedPattern.isEmpty else {
            mitmMessage = AppLocalization.string("Enter a regex URL pattern.")
            mitmMessageIsError = true
            return false
        }
        if scope == .requestHeader || scope == .responseHeader {
            guard let trimmedHeader, !trimmedHeader.isEmpty else {
                mitmMessage = AppLocalization.string("Enter a valid header name.")
                mitmMessageIsError = true
                return false
            }
        }
        var didUpdate = false
        let saved = updateMITMConfiguration { config in
            guard let idx = config.headerBodyRewrites.firstIndex(where: { $0.id == id }) else { return }
            config.headerBodyRewrites[idx].scope = scope
            config.headerBodyRewrites[idx].urlPattern = trimmedURL
            config.headerBodyRewrites[idx].headerName = (scope == .requestHeader || scope == .responseHeader)
                ? trimmedHeader
                : nil
            config.headerBodyRewrites[idx].pattern = trimmedPattern
            config.headerBodyRewrites[idx].replacement = replacement
            didUpdate = true
        }
        if saved && didUpdate && mitmConfiguration.isEnabled {
            syncMITMConfigToProvider()
        }
        return saved && didUpdate
    }

    func toggleMITMHeaderBodyRewriteRule(id: UUID) {
        guard updateMITMConfiguration({ config in
            guard let idx = config.headerBodyRewrites.firstIndex(where: { $0.id == id }) else { return }
            config.headerBodyRewrites[idx].isEnabled.toggle()
        }) else {
            return
        }
        if mitmConfiguration.isEnabled {
            syncMITMConfigToProvider()
        }
    }

    func removeMITMHeaderBodyRewriteRule(id: UUID) {
        guard updateMITMConfiguration({ config in
            config.headerBodyRewrites.removeAll { $0.id == id }
        }) else {
            return
        }
        if mitmConfiguration.isEnabled {
            syncMITMConfigToProvider()
        }
    }

    @discardableResult
    func addMITMJSScriptRule(
        name: String,
        hook: MITMScriptHook,
        urlPattern: String,
        scriptBody: String,
        timeoutMs: Int
    ) -> Bool {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedURL = urlPattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty else {
            mitmMessage = AppLocalization.string("Enter a regex URL pattern.")
            mitmMessageIsError = true
            return false
        }
        guard !scriptBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            mitmMessage = AppLocalization.string("JavaScript body must not be empty.")
            mitmMessageIsError = true
            return false
        }
        let rule = MITMJSScriptRule(
            name: trimmedName,
            hook: hook,
            urlPattern: trimmedURL,
            scriptBody: scriptBody,
            timeoutMs: timeoutMs,
            isEnabled: true
        )
        let saved = updateMITMConfiguration { config in
            config.scripts.append(rule)
        }
        if saved, mitmConfiguration.isEnabled {
            syncMITMConfigToProvider()
        }
        return saved
    }

    @discardableResult
    func updateMITMJSScriptRule(
        id: UUID,
        name: String,
        hook: MITMScriptHook,
        urlPattern: String,
        scriptBody: String,
        timeoutMs: Int
    ) -> Bool {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedURL = urlPattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty else {
            mitmMessage = AppLocalization.string("Enter a regex URL pattern.")
            mitmMessageIsError = true
            return false
        }
        guard !scriptBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            mitmMessage = AppLocalization.string("JavaScript body must not be empty.")
            mitmMessageIsError = true
            return false
        }
        var didUpdate = false
        let saved = updateMITMConfiguration { config in
            guard let idx = config.scripts.firstIndex(where: { $0.id == id }) else { return }
            config.scripts[idx].name = trimmedName
            config.scripts[idx].hook = hook
            config.scripts[idx].urlPattern = trimmedURL
            config.scripts[idx].scriptBody = scriptBody
            config.scripts[idx].timeoutMs = timeoutMs
            didUpdate = true
        }
        if saved && didUpdate && mitmConfiguration.isEnabled {
            syncMITMConfigToProvider()
        }
        return saved && didUpdate
    }

    func toggleMITMJSScriptRule(id: UUID) {
        guard updateMITMConfiguration({ config in
            guard let idx = config.scripts.firstIndex(where: { $0.id == id }) else { return }
            config.scripts[idx].isEnabled.toggle()
        }) else {
            return
        }
        if mitmConfiguration.isEnabled {
            syncMITMConfigToProvider()
        }
    }

    /// Writes the public Root CA certificate (never the private key) into a temporary
    /// `.crt` file and opens it directly in Keychain Access so the user can add and trust it
    /// with a single click.
    func installMITMRootCAInKeychain() async {
        guard !isUIReviewMode else { return }
        let authority = mitmCertificateAuthority
        let bundle: MITMRootCertificateBundle
        do {
            bundle = try await Task.detached(priority: .userInitiated) {
                try authority.loadOrCreateCA()
            }.value
            mitmPublicCertificateCache.update(publicCertificateDER: bundle.certificateDER)
            mitmCAFingerprint = bundle.sha256Fingerprint
        } catch {
            mitmMessage = localizedMITMError(error)
            mitmMessageIsError = true
            return
        }

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("AetherRoute-MITM-Root-CA.crt", isDirectory: false)
        do {
            try bundle.certificateDER.write(to: tempURL, options: [.atomic])
            let keychainURL = NSWorkspace.shared.urlForApplication(
                withBundleIdentifier: "com.apple.keychainaccess"
            ) ?? URL(fileURLWithPath: "/System/Applications/Utilities/Keychain Access.app")
            _ = try await NSWorkspace.shared.open(
                [tempURL],
                withApplicationAt: keychainURL,
                configuration: NSWorkspace.OpenConfiguration()
            )
            mitmMessage = AppLocalization.string("Opened Root CA in Keychain Access. Set SSL trust to Always Trust.")
            mitmMessageIsError = false
        } catch {
            mitmMessage = AppLocalization.format(
                "Failed to export MITM Root CA certificate: %@",
                error.localizedDescription
            )
            mitmMessageIsError = true
        }
    }

    func loadMITMRootCACertificateDER() async -> Data? {
        guard !isUIReviewMode else { return nil }
        let authority = mitmCertificateAuthority
        return await Task.detached(priority: .utility) {
            try? authority.loadIfPresent()?.certificateDER
        }.value
    }

    @discardableResult
    func addMITMStaticMockRule(
        name: String,
        urlPattern: String,
        method: String?,
        statusCode: Int,
        responseHeaders: [String: String],
        responseBody: String
    ) -> Bool {
        let trimmedMethod = method?.trimmingCharacters(in: .whitespacesAndNewlines)
        let rule = MITMStaticMockRule(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            urlPattern: urlPattern.trimmingCharacters(in: .whitespacesAndNewlines),
            method: trimmedMethod?.isEmpty == false ? trimmedMethod : nil,
            statusCode: statusCode,
            responseHeaders: responseHeaders,
            responseBody: responseBody
        )
        let saved = updateMITMConfiguration { config in
            config.staticMocks.append(rule)
        }
        if saved, mitmConfiguration.isEnabled { syncMITMConfigToProvider() }
        return saved
    }

    func toggleMITMStaticMockRule(id: UUID) {
        guard updateMITMConfiguration({ config in
            guard let idx = config.staticMocks.firstIndex(where: { $0.id == id }) else { return }
            config.staticMocks[idx].isEnabled.toggle()
        }) else { return }
        if mitmConfiguration.isEnabled { syncMITMConfigToProvider() }
    }

    func removeMITMStaticMockRule(id: UUID) {
        guard updateMITMConfiguration({ config in
            config.staticMocks.removeAll { $0.id == id }
        }) else { return }
        if mitmConfiguration.isEnabled { syncMITMConfigToProvider() }
    }

    @discardableResult
    func addMITMMapLocalRule(
        name: String,
        urlPattern: String,
        localFilePath: String,
        contentType: String?,
        statusCode: Int
    ) -> Bool {
        let trimmedContentType = contentType?.trimmingCharacters(in: .whitespacesAndNewlines)
        let rule = MITMMapLocalRule(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            urlPattern: urlPattern.trimmingCharacters(in: .whitespacesAndNewlines),
            localFilePath: localFilePath.trimmingCharacters(in: .whitespacesAndNewlines),
            contentType: trimmedContentType?.isEmpty == false ? trimmedContentType : nil,
            statusCode: statusCode
        )
        let saved = updateMITMConfiguration { config in
            config.mapLocalRules.append(rule)
        }
        if saved, mitmConfiguration.isEnabled { syncMITMConfigToProvider() }
        return saved
    }

    func toggleMITMMapLocalRule(id: UUID) {
        guard updateMITMConfiguration({ config in
            guard let idx = config.mapLocalRules.firstIndex(where: { $0.id == id }) else { return }
            config.mapLocalRules[idx].isEnabled.toggle()
        }) else { return }
        if mitmConfiguration.isEnabled { syncMITMConfigToProvider() }
    }

    func removeMITMMapLocalRule(id: UUID) {
        guard updateMITMConfiguration({ config in
            config.mapLocalRules.removeAll { $0.id == id }
        }) else { return }
        if mitmConfiguration.isEnabled { syncMITMConfigToProvider() }
    }

    @discardableResult
    func addMITMBreakpointRule(
        name: String,
        urlPattern: String,
        method: String?,
        phase: MITMBreakpointPhase
    ) -> Bool {
        let trimmedMethod = method?.trimmingCharacters(in: .whitespacesAndNewlines)
        let rule = MITMBreakpointRule(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            urlPattern: urlPattern.trimmingCharacters(in: .whitespacesAndNewlines),
            method: trimmedMethod?.isEmpty == false ? trimmedMethod : nil,
            phase: phase
        )
        let saved = updateMITMConfiguration { config in
            config.breakpoints.append(rule)
        }
        if saved, mitmConfiguration.isEnabled { syncMITMConfigToProvider() }
        return saved
    }

    func toggleMITMBreakpointRule(id: UUID) {
        guard updateMITMConfiguration({ config in
            guard let idx = config.breakpoints.firstIndex(where: { $0.id == id }) else { return }
            config.breakpoints[idx].isEnabled.toggle()
        }) else { return }
        if mitmConfiguration.isEnabled { syncMITMConfigToProvider() }
    }

    func removeMITMBreakpointRule(id: UUID) {
        guard updateMITMConfiguration({ config in
            config.breakpoints.removeAll { $0.id == id }
        }) else { return }
        if mitmConfiguration.isEnabled { syncMITMConfigToProvider() }
    }

    /// Merges MITM hostnames, URL/header rewrites, and JS scripts from an imported
    /// external ecosystem module (`.sgmodule` / `.stoverride` / Surge `.conf`).
    @discardableResult
    func applyImportedEcosystemModuleToMITM(_ module: ImportedEcosystemModule) -> Bool {
        let saved = updateMITMConfiguration { config in
            for host in module.mitmHostnames where !config.hostPatterns.contains(where: { $0.caseInsensitiveCompare(host) == .orderedSame }) {
                config.hostPatterns.append(host)
            }
            for excluded in module.excludedMITMHostnames where !config.bypassHosts.contains(where: { $0.caseInsensitiveCompare(excluded) == .orderedSame }) {
                config.bypassHosts.append(excluded)
            }
            for rewrite in module.urlRewrites where config.urlRewrites.count < MITMConfiguration.maximumRewriteRules {
                if !config.urlRewrites.contains(where: { $0.pattern == rewrite.pattern && $0.mode == rewrite.mode }) {
                    config.urlRewrites.append(rewrite)
                }
            }
            for header in module.headerRewrites where config.headerBodyRewrites.count < MITMConfiguration.maximumRewriteRules {
                if !config.headerBodyRewrites.contains(where: { $0.urlPattern == header.urlPattern && $0.headerName == header.headerName && $0.scope == header.scope }) {
                    config.headerBodyRewrites.append(header)
                }
            }
            for script in module.scripts where config.scripts.count < MITMConfiguration.maximumScripts {
                if !config.scripts.contains(where: { $0.name == script.name && $0.urlPattern == script.urlPattern }) {
                    config.scripts.append(script)
                }
            }
        }
        if saved, mitmConfiguration.isEnabled { syncMITMConfigToProvider() }
        return saved
    }

    func removeMITMJSScriptRule(id: UUID) {
        guard updateMITMConfiguration({ config in
            config.scripts.removeAll { $0.id == id }
        }) else {
            return
        }
        if mitmConfiguration.isEnabled {
            syncMITMConfigToProvider()
        }
    }

    func refreshHTTPCaptures(matchingHost destination: String? = nil) async -> [MITMHTTPCaptureEntry] {
        await fetchMITMHTTPCaptures(matchingHost: destination)
    }

    func fetchMITMHTTPCaptures(matchingHost destination: String? = nil) async -> [MITMHTTPCaptureEntry] {
        guard !isUIReviewMode, state == .connected, mitmConfiguration.isEnabled else {
            return []
        }
        do {
            let entries = try await makeProxySelectionProviderClient().httpCaptures()
            let filtered: [MITMHTTPCaptureEntry]
            if let destination, !destination.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let targetHost = Self.normalizedHost(from: destination)
                filtered = entries.filter { entry in
                    Self.normalizedHost(from: entry.host).caseInsensitiveCompare(targetHost) == .orderedSame
                }
            } else {
                filtered = entries
            }
            return filtered.sorted { $0.id > $1.id }
        } catch {
            return []
        }
    }

    func fetchMITMScriptNotifications() async -> [MITMScriptNotification] {
        guard !isUIReviewMode, state == .connected, mitmConfiguration.isEnabled else {
            return []
        }
        do {
            let events = try await makeProxySelectionProviderClient().mitmNotifications()
            return events.sorted { $0.id > $1.id }
        } catch {
            return []
        }
    }

    @discardableResult
    private func updateMITMConfiguration(
        _ mutate: (inout MITMConfiguration) -> Void
    ) -> Bool {
        var candidate = mitmConfiguration
        mutate(&candidate)
        do {
            let validated = try candidate.validated()
            try mitmConfigurationStore.save(validated)
            mitmConfiguration = validated
            mitmMessage = nil
            mitmMessageIsError = false
            return true
        } catch {
            mitmMessage = localizedMITMError(error)
            mitmMessageIsError = true
            return false
        }
    }

    private func localizedMITMError(_ error: Error) -> String {
        if let configError = error as? MITMConfigurationError {
            switch configError {
            case .unsupportedVersion:
                return AppLocalization.string("MITM configuration version is unsupported.")
            case let .invalidRegex(pattern):
                return AppLocalization.format("Invalid regular expression pattern: %@", pattern)
            case let .invalidTimeout(timeout):
                return AppLocalization.format(
                    "Script timeout %@ ms must be between 1 and 2000 ms.",
                    String(timeout)
                )
            case .invalidScriptName:
                return AppLocalization.string("Script name must not be empty.")
            case let .invalidStatusCode(code):
                return AppLocalization.format("HTTP status code %@ must be between 100 and 599.", String(code))
            case .invalidRuleName:
                return AppLocalization.string("Rule name must not be empty.")
            case .invalidLocalFilePath:
                return AppLocalization.string("Local file path must not be empty.")
            case .tooManyRules:
                return AppLocalization.string("Too many MITM rules configured.")
            }
        }
        if let validationError = error as? MITMValidationError {
            switch validationError {
            case let .mapLocalFileUnreadable(ruleName, path):
                return AppLocalization.format(
                    "Map Local rule '%@' could not read file at '%@'.",
                    ruleName,
                    path
                )
            case let .mapLocalFileTooLarge(ruleName, maxBytes):
                return AppLocalization.format(
                    "Map Local rule '%@' exceeds the %@ KiB file size limit.",
                    ruleName,
                    String(maxBytes / 1024)
                )
            case let .payloadTooLarge(byteCount, maxBytes):
                let actualKiB = (byteCount + 1023) / 1024
                return AppLocalization.format(
                    "MITM configuration payload (%@ KiB) exceeds the %@ KiB XPC limit.",
                    String(actualKiB),
                    String(maxBytes / 1024)
                )
            }
        }
        if let localizedError = error as? LocalizedError,
           let description = localizedError.errorDescription,
           !description.isEmpty {
            return description
        }
        return error.localizedDescription
    }

    private static func normalizedHost(from endpoint: String) -> String {
        let trimmed = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("[") {
            if let closing = trimmed.firstIndex(of: "]") {
                return String(trimmed[trimmed.index(after: trimmed.startIndex)..<closing])
            }
            return trimmed
        }
        if let lastColon = trimmed.lastIndex(of: ":"),
           !trimmed[trimmed.index(after: lastColon)...].contains(":") {
            let portCandidate = trimmed[trimmed.index(after: lastColon)...]
            if portCandidate.allSatisfy(\.isNumber) {
                return String(trimmed[..<lastColon])
            }
        }
        return trimmed
    }
}
