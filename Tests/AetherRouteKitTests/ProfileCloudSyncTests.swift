import CryptoKit
import Foundation
import XCTest
@testable import AetherRouteKit

final class ProfileCloudSyncTests: XCTestCase {

    func testCloudSyncPayloadSerialization() throws {
        let fakeData = "Encrypted-Ciphertext-Payload".data(using: .utf8)!
        let payload = CloudSyncPayload(
            version: 1,
            updatedAtUnixMilliseconds: 1700000000000,
            deviceIdentifier: "MacBookPro-M4",
            encryptedData: fakeData,
            sha256: "abc123def456"
        )

        let encoded = try JSONEncoder().encode(payload)
        let decoded = try JSONDecoder().decode(CloudSyncPayload.self, from: encoded)

        XCTAssertEqual(decoded.version, 1)
        XCTAssertEqual(decoded.deviceIdentifier, "MacBookPro-M4")
        XCTAssertEqual(decoded.updatedAtUnixMilliseconds, 1700000000000)
        XCTAssertEqual(decoded.encryptedData, fakeData)
        XCTAssertEqual(decoded.sha256, "abc123def456")
    }

    func testSynchronizableProfileKeyStore() {
        let syncStore = DataProtectionProfileKeyStore(
            service: "com.aetherroute.profile-encryption.cloud-sync",
            isSynchronizable: true
        )
        XCTAssertTrue(syncStore.isSynchronizable)

        let localStore = DataProtectionProfileKeyStore(
            service: "com.aetherroute.profile-encryption",
            isSynchronizable: false
        )
        XCTAssertFalse(localStore.isSynchronizable)
    }

    func testSharedKeychainAndKVSResolution() throws {
        let mockInfo: [String: Any] = [
            AppConstants.sharedKeychainAccessGroupInfoKey: "5984KQD4D7.com.aetherroute.shared",
            AppConstants.sharedKVSIdentifierInfoKey: "5984KQD4D7.com.aetherroute.shared.kvstore",
            AppConstants.keychainAccessGroupInfoKey: "5984KQD4D7.com.aetherroute.desktop.shared"
        ]

        let sharedGroup = try AppConstants.sharedKeychainAccessGroup(infoDictionary: mockInfo)
        XCTAssertEqual(sharedGroup, "5984KQD4D7.com.aetherroute.shared")

        let fallbackGroup = try AppConstants.sharedKeychainAccessGroup(infoDictionary: [
            AppConstants.keychainAccessGroupInfoKey: "5984KQD4D7.com.aetherroute.desktop.shared"
        ])
        XCTAssertEqual(fallbackGroup, "5984KQD4D7.com.aetherroute.desktop.shared")

        let sharedKVS = AppConstants.sharedKVSIdentifier(bundle: .main)
        XCTAssertTrue(sharedKVS == nil || !sharedKVS!.isEmpty)
    }

    func testCloudSyncPayloadEncryptionAndDecryptionRoundTrip() throws {
        let keyStore = InMemoryProfileKeyStore()
        let masterKey = try keyStore.loadOrCreateKey(keyID: ProfileCloudSyncManager.cloudSyncKeyID)
        XCTAssertEqual(masterKey.count, 32)

        let catalog = ProfileCatalog(
            activeProfileID: UUID(),
            profiles: [
                ManagedProfile(
                    profile: ActiveProfile(
                        name: "Mac Sync Node",
                        yaml: "proxies:\n  - {name: Edge-1, type: ss, server: 1.1.1.1, port: 443, cipher: aes-128-gcm, password: test}\n"
                    )
                )
            ]
        )

        let catalogData = try JSONEncoder().encode(catalog)
        let symmetricKey = SymmetricKey(data: masterKey)

        // Encrypt with AES-256-GCM
        let sealedBox = try AES.GCM.seal(catalogData, using: symmetricKey)
        guard let combined = sealedBox.combined else {
            XCTFail("Failed to produce combined ciphertext")
            return
        }

        let sha256 = SHA256.hash(data: combined).map { String(format: "%02x", $0) }.joined()
        let payload = CloudSyncPayload(
            deviceIdentifier: "mac-test-device",
            encryptedData: combined,
            sha256: sha256
        )

        // Decrypt
        let receivedSealedBox = try AES.GCM.SealedBox(combined: payload.encryptedData)
        let decryptedData = try AES.GCM.open(receivedSealedBox, using: symmetricKey)
        let decryptedCatalog = try JSONDecoder().decode(ProfileCatalog.self, from: decryptedData)

        XCTAssertEqual(decryptedCatalog.profiles.count, 1)
        XCTAssertEqual(decryptedCatalog.profiles.first?.profile.name, "Mac Sync Node")
    }

    func testNotificationNameDefined() {
        XCTAssertEqual(
            Notification.Name.aetherRouteCloudSyncDidUpdateProfiles.rawValue,
            "com.aetherroute.cloudSyncDidUpdateProfiles"
        )
    }

    func testValidateSharedKeychainAccessGroupSuccess() throws {
        let validated = try AppConstants.validateKeychainAccessGroup("5984KQD4D7.com.aetherroute.shared")
        XCTAssertEqual(validated, "5984KQD4D7.com.aetherroute.shared")

        let localValidated = try AppConstants.validateKeychainAccessGroup("5984KQD4D7.com.aetherroute.desktop.shared")
        XCTAssertEqual(localValidated, "5984KQD4D7.com.aetherroute.desktop.shared")
    }

    func testValidateSharedKeychainAccessGroupRejectsInvalidSuffix() {
        XCTAssertThrowsError(
            try AppConstants.validateKeychainAccessGroup("5984KQD4D7.com.aetherroute.unknown")
        ) { error in
            XCTAssertEqual(
                error as? KeychainAccessGroupResolutionError,
                .unexpectedSuffix("5984KQD4D7.com.aetherroute.unknown")
            )
        }
    }

    func testCloudSyncPayloadSHA256IntegrityFailure() throws {
        let fakeData = "Encrypted-Ciphertext-Payload".data(using: .utf8)!
        let correctSHA = SHA256.hash(data: fakeData).map { String(format: "%02x", $0) }.joined()
        let corruptedSHA = "0000000000000000000000000000000000000000000000000000000000000000"

        let payload = CloudSyncPayload(
            deviceIdentifier: "test-device",
            encryptedData: fakeData,
            sha256: corruptedSHA
        )

        let actualSHA = SHA256.hash(data: payload.encryptedData).map { String(format: "%02x", $0) }.joined()
        XCTAssertNotEqual(actualSHA, payload.sha256)
        XCTAssertEqual(actualSHA, correctSHA)
    }

    func testUserRulesSnapshotEncryptionAndSmartMergeRoundTrip() throws {
        let keyStore = InMemoryProfileKeyStore()
        _ = try keyStore.loadOrCreateKey(keyID: ProfileCloudSyncManager.cloudSyncKeyID)

        let remoteCustomRules = [
            CustomRule(kind: .geoSite, value: "openai", target: .proxy("AI-Group")),
            CustomRule(kind: .dstPort, value: "443", target: .direct),
            CustomRule(kind: .domainSuffix, value: "apple.com", target: .direct),
        ]
        let remoteBypassPolicy = try BypassPolicy(rules: [
            BypassRule(kind: .domainSuffix, value: "corp.internal"),
            BypassRule(kind: .ipv4CIDR, value: "10.20.0.0/16"),
        ]).validated()

        let remoteSnapshot = CloudSyncUserRulesSnapshot(
            customRules: remoteCustomRules,
            bypassPolicy: remoteBypassPolicy
        )
        let encryptedPayload = try ProfileCloudSyncManager.encryptUserRulesSnapshot(
            remoteSnapshot,
            deviceIdentifier: "iPad-Pro-M4",
            keyStore: keyStore
        )

        let localCustomRules = [
            CustomRule(kind: .domainSuffix, value: "apple.com", target: .direct),
            CustomRule(kind: .ipCIDR, value: "100.64.0.0/10", target: .direct, noResolve: true),
        ]
        let localBypassPolicy = try BypassPolicy(rules: [
            BypassRule(kind: .domainSuffix, value: "corp.internal"),
            BypassRule(kind: .domainSuffix, value: "home.arpa"),
        ]).validated()

        let merged = try ProfileCloudSyncManager.decryptAndMergeUserRulesSnapshot(
            encryptedPayload,
            localRules: localCustomRules,
            localBypassPolicy: localBypassPolicy,
            keyStore: keyStore
        )

        // Deduplicated union of local (2) + remote (3, 1 overlapping) = 4 custom rules
        XCTAssertEqual(merged.customRules.count, 4)
        XCTAssertEqual(merged.customRules[0].value, "apple.com")
        XCTAssertEqual(merged.customRules[1].value, "100.64.0.0/10")
        XCTAssertEqual(merged.customRules[2].kind, .geoSite)
        XCTAssertEqual(merged.customRules[2].value, "openai")
        XCTAssertEqual(merged.customRules[3].kind, .dstPort)
        XCTAssertEqual(merged.customRules[3].value, "443")

        // Deduplicated union of local (2) + remote (2, 1 overlapping) = 3 bypass rules
        XCTAssertEqual(merged.bypassPolicy.rules.count, 3)
        XCTAssertEqual(merged.bypassPolicy.domains, ["corp.internal", "home.arpa"])
        XCTAssertEqual(merged.bypassPolicy.ipv4CIDRs, ["10.20.0.0/16"])
    }

    // MARK: - Deletions and edits across devices (1.8.7)

    private func roundTrip(
        _ snapshot: CloudSyncUserRulesSnapshot,
        intoLocal rules: [CustomRule],
        metadata: RuleSyncMetadata,
        bypass: BypassPolicy = .empty,
        bypassSync: RuleSyncMetadata = .empty,
        keyStore: InMemoryProfileKeyStore
    ) throws -> CloudSyncUserRulesSnapshot {
        let payload = try ProfileCloudSyncManager.encryptUserRulesSnapshot(
            snapshot, deviceIdentifier: "other-mac", keyStore: keyStore
        )
        return try ProfileCloudSyncManager.decryptAndMergeUserRulesSnapshot(
            payload,
            localRules: rules,
            localBypassPolicy: bypass,
            localCustomRuleSync: metadata,
            localBypassSync: bypassSync,
            keyStore: keyStore
        )
    }

    func testDeletedRuleStaysDeletedOnBothDevices() throws {
        let keyStore = InMemoryProfileKeyStore()
        _ = try keyStore.loadOrCreateKey(keyID: ProfileCloudSyncManager.cloudSyncKeyID)
        let kept = CustomRule(kind: .domainSuffix, value: "kept.example", target: .direct)
        let removed = CustomRule(kind: .domainSuffix, value: "removed.example", target: .direct)

        // Mac A deletes `removed`; Mac B still has both, with no metadata
        // (as written by 1.8.6).
        var macA = RuleSyncMetadata.empty
        macA.recordChanges(from: [kept, removed], to: [kept])
        let onA = try roundTrip(
            CloudSyncUserRulesSnapshot(customRules: [kept, removed]),
            intoLocal: [kept], metadata: macA, keyStore: keyStore
        )
        XCTAssertEqual(onA.customRules.map(\.id), [kept.id])

        // B merges what A published: the deletion reaches B too.
        let onB = try roundTrip(onA, intoLocal: [kept, removed], metadata: .empty, keyStore: keyStore)
        XCTAssertEqual(onB.customRules.map(\.id), [kept.id])
        // And A, merging B's result again, still does not restore it.
        let again = try roundTrip(onB, intoLocal: [kept], metadata: onA.customRuleSync ?? .empty, keyStore: keyStore)
        XCTAssertEqual(again.customRules.map(\.id), [kept.id])
    }

    func testNewerEditOfTheSameRuleWins() throws {
        let keyStore = InMemoryProfileKeyStore()
        _ = try keyStore.loadOrCreateKey(keyID: ProfileCloudSyncManager.cloudSyncKeyID)
        let original = CustomRule(kind: .domainSuffix, value: "edited.example", target: .direct)
        var proxied = original
        proxied.target = .proxy("Proxy")
        let older = Date(timeIntervalSince1970: 1_000)
        let newer = Date(timeIntervalSince1970: 2_000)

        var local = RuleSyncMetadata.empty
        local.recordChanges(from: [], to: [original], at: older)
        var remote = RuleSyncMetadata.empty
        remote.recordChanges(from: [], to: [proxied], at: newer)
        let merged = try roundTrip(
            CloudSyncUserRulesSnapshot(customRules: [proxied], customRuleSync: remote),
            intoLocal: [original], metadata: local, keyStore: keyStore
        )
        XCTAssertEqual(merged.customRules, [proxied])

        // The local edit wins when it is the newer one.
        let mergedBack = try roundTrip(
            CloudSyncUserRulesSnapshot(customRules: [original], customRuleSync: local),
            intoLocal: [proxied], metadata: remote, keyStore: keyStore
        )
        XCTAssertEqual(mergedBack.customRules, [proxied])
    }

    func testSameMatchWithAnotherTargetIsNotDuplicated() throws {
        let keyStore = InMemoryProfileKeyStore()
        _ = try keyStore.loadOrCreateKey(keyID: ProfileCloudSyncManager.cloudSyncKeyID)
        let local = CustomRule(kind: .domainSuffix, value: "Example.com", target: .direct)
        let remote = CustomRule(kind: .domainSuffix, value: "example.com", target: .reject)
        let merged = try roundTrip(
            CloudSyncUserRulesSnapshot(customRules: [remote]),
            intoLocal: [local], metadata: .empty, keyStore: keyStore
        )
        XCTAssertEqual(merged.customRules.map(\.id), [local.id])
    }

    func testBypassRuleDeletionSurvivesSync() throws {
        let keyStore = InMemoryProfileKeyStore()
        _ = try keyStore.loadOrCreateKey(keyID: ProfileCloudSyncManager.cloudSyncKeyID)
        let kept = try BypassRule(kind: .domainSuffix, value: "kept.internal")
        let removed = try BypassRule(kind: .domainSuffix, value: "removed.internal")
        var sync = RuleSyncMetadata.empty
        sync.recordChanges(from: [kept, removed], to: [kept])
        let merged = try roundTrip(
            CloudSyncUserRulesSnapshot(bypassPolicy: try BypassPolicy(rules: [kept, removed]).validated()),
            intoLocal: [], metadata: .empty,
            bypass: try BypassPolicy(rules: [kept]).validated(), bypassSync: sync,
            keyStore: keyStore
        )
        XCTAssertEqual(merged.bypassPolicy.rules.map(\.id), [kept.id])
    }

    func testStoreRecordsDeletionsButNotSynchronizedWrites() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = CustomRuleStore(directoryURL: directory)
        let first = CustomRule(kind: .domainSuffix, value: "a.example", target: .direct)
        let second = CustomRule(kind: .domainSuffix, value: "b.example", target: .direct)
        try store.save([first, second])
        try store.delete(id: second.id)
        let metadata = store.loadSyncMetadata()
        XCTAssertNotNil(metadata.deletedAt[second.id.uuidString])
        XCTAssertNotNil(metadata.modifiedAt[first.id.uuidString])

        // A synchronized write keeps exactly the metadata it was given.
        try store.saveSynchronized([first], metadata: .empty)
        XCTAssertEqual(store.loadSyncMetadata(), .empty)
        // Reordering is not an edit.
        try store.save([first, second])
        let stamped = store.loadSyncMetadata().modifiedAt[first.id.uuidString]
        try store.save([second, first])
        XCTAssertEqual(store.loadSyncMetadata().modifiedAt[first.id.uuidString], stamped)
    }

    // MARK: - Cross-Device Account Fingerprint & Cloud Archive Diagnostics (2.2.1)

    func testKeyFingerprintDeterministicAndDomainSeparated() {
        let keyA = Data((0..<32).map { UInt8($0) })
        let keyB = Data((0..<32).map { UInt8(255 - $0) })
        let shortKey = Data([1, 2, 3, 4])

        let fingerprintA1 = ProfileCloudSyncManager.keyFingerprint(for: keyA)
        let fingerprintA2 = ProfileCloudSyncManager.keyFingerprint(for: keyA)
        let fingerprintB = ProfileCloudSyncManager.keyFingerprint(for: keyB)

        XCTAssertNotNil(fingerprintA1)
        XCTAssertEqual(fingerprintA1, fingerprintA2)
        XCTAssertNotEqual(fingerprintA1, fingerprintB)
        XCTAssertNil(ProfileCloudSyncManager.keyFingerprint(for: shortKey))
        XCTAssertTrue(
            fingerprintA1?.range(of: #"^#[0-9A-F]{4}-[0-9A-F]{4}$"#, options: .regularExpression) != nil,
            "Expected #XXXX-XXXX pairing code format, got \(String(describing: fingerprintA1))"
        )
    }

    func testCloudSyncPayloadPreservesDeviceNameAndBackwardCompatibility() throws {
        let payloadWithName = CloudSyncPayload(
            version: 1,
            updatedAtUnixMilliseconds: 1_700_000_123_000,
            deviceIdentifier: "device-uuid-1",
            deviceName: "ChenXu's MacBook Pro",
            encryptedData: Data("cipher".utf8),
            sha256: "abc"
        )
        let data = try JSONEncoder().encode(payloadWithName)
        let decoded = try JSONDecoder().decode(CloudSyncPayload.self, from: data)
        XCTAssertEqual(decoded.deviceName, "ChenXu's MacBook Pro")
        XCTAssertEqual(decoded.displayDeviceName, "ChenXu's MacBook Pro")

        let legacyJSON = """
        {
          "version": 1,
          "updatedAtUnixMilliseconds": 1700000123000,
          "deviceIdentifier": "legacy-device-id",
          "encryptedData": "Y2lwaGVy",
          "sha256": "abc"
        }
        """.data(using: .utf8)!
        let legacyDecoded = try JSONDecoder().decode(CloudSyncPayload.self, from: legacyJSON)
        XCTAssertNil(legacyDecoded.deviceName)
        XCTAssertEqual(legacyDecoded.displayDeviceName, "legacy-device-id")
    }

    @MainActor
    func testDiagnosticsSnapshotReflectsAccountKeyFingerprintAndRemoteArchive() async throws {
        final class InMemoryKVS: CloudKeyValueStoring, @unchecked Sendable {
            private var storage: [String: Data] = [:]
            func synchronize() -> Bool { true }
            func data(forKey defaultName: String) -> Data? { storage[defaultName] }
            func set(_ value: Any?, forKey defaultName: String) {
                storage[defaultName] = value as? Data
            }
        }

        let kvs = InMemoryKVS()
        let sharedKeyStore = InMemoryProfileKeyStore()
        let macDir = FileManager.default.temporaryDirectory.appendingPathComponent("mac-\(UUID().uuidString)")
        let iosDir = FileManager.default.temporaryDirectory.appendingPathComponent("ios-\(UUID().uuidString)")
        defer {
            try? FileManager.default.removeItem(at: macDir)
            try? FileManager.default.removeItem(at: iosDir)
        }

        let macCatalogStore = ProfileCatalogStore(directoryURL: macDir, keyStore: sharedKeyStore)
        let iosCatalogStore = ProfileCatalogStore(directoryURL: iosDir, keyStore: sharedKeyStore)
        let validYAML = "proxies:\n  - {name: Edge-1, type: ss, server: 1.1.1.1, port: 443, cipher: aes-128-gcm, password: test}\n"
        let profile1 = ManagedProfile(profile: ActiveProfile(name: "Tokyo", yaml: validYAML))
        let profile2 = ManagedProfile(profile: ActiveProfile(name: "Singapore", yaml: validYAML))
        try macCatalogStore.replaceCatalog(
            ProfileCatalog(
                activeProfileID: profile1.id,
                profiles: [profile1, profile2]
            )
        )

        let macManager = ProfileCloudSyncManager(
            kvStore: kvs,
            keyStore: sharedKeyStore,
            catalogStore: macCatalogStore,
            deviceIdentifier: "mac-id-01",
            deviceName: "MacBook Pro"
        )
        macManager.isCloudSyncEnabled = true
        let pushed = try await macManager.forcePushToCloud()
        XCTAssertTrue(pushed)

        let iosManager = ProfileCloudSyncManager(
            kvStore: kvs,
            keyStore: sharedKeyStore,
            catalogStore: iosCatalogStore,
            deviceIdentifier: "ios-id-02",
            deviceName: "iPhone 16 Pro"
        )
        let macDiag = macManager.inspectDiagnostics(ubiquityIdentityAvailable: true)
        let iosDiag = iosManager.inspectDiagnostics(ubiquityIdentityAvailable: true)

        XCTAssertTrue(iosDiag.isICloudAccountSignedIn)
        XCTAssertTrue(iosDiag.isEncryptionKeyAvailable)
        XCTAssertNotNil(iosDiag.pairingFingerprint)
        XCTAssertEqual(macDiag.pairingFingerprint, iosDiag.pairingFingerprint)
        XCTAssertEqual(iosDiag.localStorageDirectoryPath, iosDir.path)

        let archive = try XCTUnwrap(iosDiag.remoteArchive)
        XCTAssertEqual(archive.profileCount, 2)
        XCTAssertEqual(archive.sourceDeviceIdentifier, "mac-id-01")
        XCTAssertEqual(archive.sourceDeviceName, "MacBook Pro")
        XCTAssertFalse(archive.isFromCurrentDevice)
        XCTAssertTrue(archive.payloadByteCount > 0)
    }

    // MARK: - CloudKit Private DB Cross-Platform Sync Engine

    private final class MockCloudKitTransport: CloudKitSyncTransporting, @unchecked Sendable {
        let isAvailable: Bool
        let unavailabilityReason: String?
        private let lock = NSLock()
        private var records: [CloudKitSyncRecordKind: CloudKitEncryptedRecord] = [:]

        init(isAvailable: Bool = true, unavailabilityReason: String? = nil) {
            self.isAvailable = isAvailable
            self.unavailabilityReason = unavailabilityReason
        }

        func storedRecord(for kind: CloudKitSyncRecordKind) -> CloudKitEncryptedRecord? {
            lock.withLock { records[kind] }
        }

        func fetchRecord(kind: CloudKitSyncRecordKind) async throws -> CloudKitEncryptedRecord? {
            guard isAvailable else { throw CloudSyncError.cloudUnavailable }
            return lock.withLock { records[kind] }
        }

        func saveRecord(_ record: CloudKitEncryptedRecord) async throws {
            guard isAvailable else { throw CloudSyncError.cloudUnavailable }
            lock.withLock { records[record.kind] = record }
        }

        func deleteRecord(kind: CloudKitSyncRecordKind) async throws {
            guard isAvailable else { throw CloudSyncError.cloudUnavailable }
            lock.withLock { _ = records.removeValue(forKey: kind) }
        }
    }

    private final class TestInMemoryKVS: CloudKeyValueStoring, @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [String: Data] = [:]
        func synchronize() -> Bool { true }
        func data(forKey defaultName: String) -> Data? { lock.withLock { storage[defaultName] } }
        func set(_ value: Any?, forKey defaultName: String) {
            lock.withLock { storage[defaultName] = value as? Data }
        }
    }

    @MainActor
    func testCloudKitEntitlementProbePreventsCrashWhenUnentitledAndFallsBackToKVS() async throws {
        // Must NEVER instantiate CKContainer(identifier:) when entitlement is absent
        let transport = CloudKitSyncTransport(
            containerIdentifier: CloudKitSyncTransport.defaultContainerIdentifier,
            entitlementChecker: { _ in false }
        )
        XCTAssertFalse(transport.isAvailable)
        let reason = try XCTUnwrap(transport.unavailabilityReason)
        XCTAssertTrue(reason.contains(CloudKitSyncTransport.defaultContainerIdentifier))

        do {
            _ = try await transport.fetchRecord(kind: .profileCatalog)
            XCTFail("Unentitled transport must throw cloudUnavailable without crashing")
        } catch let error as CloudSyncError {
            XCTAssertEqual(error, .cloudUnavailable)
        }

        // Manager seamlessly falls back to KVS and surfaces clear diagnostics
        let kvs = TestInMemoryKVS()
        let keyStore = InMemoryProfileKeyStore()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ck-fallback-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let catalogStore = ProfileCatalogStore(directoryURL: dir, keyStore: keyStore)
        let yaml = "proxies:\n  - {name: HK, type: ss, server: 1.1.1.1, port: 443, cipher: aes-128-gcm, password: p}\n"
        let profile = ManagedProfile(profile: ActiveProfile(name: "FallbackNode", yaml: yaml))
        try catalogStore.replaceCatalog(ProfileCatalog(activeProfileID: profile.id, profiles: [profile]))

        let manager = ProfileCloudSyncManager(
            kvStore: kvs,
            keyStore: keyStore,
            catalogStore: catalogStore,
            cloudKitTransport: transport,
            deviceIdentifier: "mac-fallback-01",
            deviceName: "Mac Fallback"
        )
        manager.isCloudSyncEnabled = true
        let pushed = try await manager.forcePushToCloud()
        XCTAssertTrue(pushed)
        XCTAssertNotNil(kvs.data(forKey: CloudSyncPayload.storageKey))

        let diag = manager.inspectDiagnostics(ubiquityIdentityAvailable: true)
        XCTAssertEqual(diag.activeTransport, .kvsFallback)
        XCTAssertNotNil(diag.cloudKitDiagnosticReason)
    }

    func testCloudKitEncryptedRecordAADBindingPreventsCrossPurposeSubstitution() throws {
        let key = Data((0..<32).map { UInt8($0 ^ 0x5A) })
        let plaintext = Data("{\"catalog\":\"secret\"}".utf8)
        let record = try CloudKitEncryptedRecord.seal(
            plaintext: plaintext,
            kind: .profileCatalog,
            deviceIdentifier: "mac-01",
            deviceName: "Mac Studio",
            key: key
        )
        XCTAssertEqual(record.version, CloudKitEncryptedRecord.currentVersion)
        XCTAssertEqual(record.kind, .profileCatalog)
        XCTAssertEqual(record.kind.recordName, "profile_catalog.v1")
        XCTAssertEqual(record.kind.purpose, "profile_catalog")
        XCTAssertFalse(record.usesAssetStorage)

        // Valid open with matching kind succeeds
        let opened = try record.open(using: key, expectedKind: .profileCatalog)
        XCTAssertEqual(opened, plaintext)

        // Cross-purpose substitution (opening profile_catalog ciphertext as user_rules) must fail AEAD AAD verification
        let forgedRecord = CloudKitEncryptedRecord(
            version: record.version,
            kind: .userRules,
            updatedAtUnixMilliseconds: record.updatedAtUnixMilliseconds,
            deviceIdentifier: record.deviceIdentifier,
            deviceName: record.deviceName,
            sha256: record.sha256,
            ciphertext: record.ciphertext,
            usesAssetStorage: record.usesAssetStorage
        )
        XCTAssertThrowsError(try forgedRecord.open(using: key, expectedKind: .userRules)) { error in
            XCTAssertEqual(error as? CloudSyncError, .decryptionFailed)
        }
    }

    @MainActor
    func testCloudKitSyncBreaks980KBLimitViaAssetStorageAndMigratesFromKVS() async throws {
        let kvs = TestInMemoryKVS()
        let ckTransport = MockCloudKitTransport(isAvailable: true)
        let sharedKeyStore = InMemoryProfileKeyStore()

        let dirA = FileManager.default.temporaryDirectory.appendingPathComponent("ck-large-a-\(UUID().uuidString)")
        let dirB = FileManager.default.temporaryDirectory.appendingPathComponent("ck-large-b-\(UUID().uuidString)")
        defer {
            try? FileManager.default.removeItem(at: dirA)
            try? FileManager.default.removeItem(at: dirB)
        }

        // Build > 1.1 MB of incompressible base64 entropy across profiles so even after zlib
        // compression, the AES-GCM ciphertext exceeds BOTH the 256 KB CKAsset threshold AND the 980 KB KVS limit.
        var profiles: [ManagedProfile] = []
        var rngState: UInt64 = 0x1234_5678_9ABC_DEF0
        for idx in 0..<8 {
            var entropyBytes = [UInt8](repeating: 0, count: 160_000)
            for i in entropyBytes.indices {
                rngState = rngState &* 6364136223846793005 &+ 1442695040888963407
                entropyBytes[i] = UInt8(truncatingIfNeeded: rngState >> 32)
            }
            let b64 = Data(entropyBytes).base64EncodedString()
            let yaml = """
            # entropy-\(idx): \(b64)
            proxies:
              - {name: "N-\(idx)", type: ss, server: "s\(idx).example.com", port: 443, cipher: aes-128-gcm, password: "pw-\(idx)"}
            """
            profiles.append(ManagedProfile(profile: ActiveProfile(name: "Large-\(idx)", yaml: yaml)))
        }

        let storeA = ProfileCatalogStore(directoryURL: dirA, keyStore: sharedKeyStore)
        try storeA.replaceCatalog(ProfileCatalog(activeProfileID: profiles.first?.id, profiles: profiles))
        let storeB = ProfileCatalogStore(directoryURL: dirB, keyStore: sharedKeyStore)

        let managerA = ProfileCloudSyncManager(
            kvStore: kvs,
            keyStore: sharedKeyStore,
            catalogStore: storeA,
            cloudKitTransport: ckTransport,
            deviceIdentifier: "mac-large-A",
            deviceName: "Mac A"
        )
        managerA.isCloudSyncEnabled = true
        let pushed = try await managerA.forcePushToCloud()
        XCTAssertTrue(pushed)

        let savedRecord = try XCTUnwrap(ckTransport.storedRecord(for: .profileCatalog))
        XCTAssertTrue(savedRecord.usesAssetStorage, "Large ciphertext (> 256 KB) must use CKAsset storage")
        XCTAssertGreaterThan(savedRecord.ciphertext.count, 1_000_000, "Ciphertext must exceed legacy 980 KB KVS ceiling")

        // Device B pulls large catalog from CloudKit
        let managerB = ProfileCloudSyncManager(
            kvStore: kvs,
            keyStore: sharedKeyStore,
            catalogStore: storeB,
            cloudKitTransport: ckTransport,
            deviceIdentifier: "ios-large-B",
            deviceName: "iPhone B"
        )
        managerB.isCloudSyncEnabled = true
        let syncedB = try await managerB.sync()
        XCTAssertTrue(syncedB)
        let loadedB = try storeB.loadOrMigrate()
        XCTAssertEqual(loadedB.profiles.count, 8)

        // Conflict merge: Device B adds a new profile and syncs; Device A syncs and receives it
        let extraYAML = "proxies:\n  - {name: Extra, type: ss, server: 1.1.1.1, port: 443, cipher: aes-128-gcm, password: p}\n"
        let updatedB = ProfileCatalog(
            activeProfileID: loadedB.activeProfileID,
            profiles: loadedB.profiles + [ManagedProfile(profile: ActiveProfile(name: "From-iPhone", yaml: extraYAML))]
        )
        try storeB.replaceCatalog(updatedB)
        _ = try await managerB.sync()
        _ = try await managerA.sync()
        let mergedA = try storeA.loadOrMigrate()
        XCTAssertEqual(mergedA.profiles.count, 9)
        XCTAssertTrue(mergedA.profiles.contains { $0.profile.name == "From-iPhone" })

        // Verify legacy KVS -> CloudKit automatic migration
        let legacyKVS = TestInMemoryKVS()
        let freshCK = MockCloudKitTransport(isAvailable: true)
        let dirLegacy = FileManager.default.temporaryDirectory.appendingPathComponent("ck-mig-src-\(UUID().uuidString)")
        let dirTarget = FileManager.default.temporaryDirectory.appendingPathComponent("ck-mig-dst-\(UUID().uuidString)")
        defer {
            try? FileManager.default.removeItem(at: dirLegacy)
            try? FileManager.default.removeItem(at: dirTarget)
        }
        let legacyStore = ProfileCatalogStore(directoryURL: dirLegacy, keyStore: sharedKeyStore)
        let legacyProfile = ManagedProfile(profile: ActiveProfile(name: "LegacyKVSProfile", yaml: extraYAML))
        try legacyStore.replaceCatalog(ProfileCatalog(activeProfileID: legacyProfile.id, profiles: [legacyProfile]))

        // Push to KVS only (simulating pre-CloudKit build)
        let legacyOnlyManager = ProfileCloudSyncManager(
            kvStore: legacyKVS,
            keyStore: sharedKeyStore,
            catalogStore: legacyStore,
            cloudKitTransport: nil,
            deviceIdentifier: "old-mac",
            deviceName: "Old Mac"
        )
        legacyOnlyManager.isCloudSyncEnabled = true
        _ = try await legacyOnlyManager.forcePushToCloud()
        XCTAssertNotNil(legacyKVS.data(forKey: CloudSyncPayload.storageKey))
        XCTAssertNil(freshCK.storedRecord(for: .profileCatalog))

        // New device with CloudKit enabled syncs -> migrates legacy KVS record into CloudKit!
        let targetStore = ProfileCatalogStore(directoryURL: dirTarget, keyStore: sharedKeyStore)
        let migratingManager = ProfileCloudSyncManager(
            kvStore: legacyKVS,
            keyStore: sharedKeyStore,
            catalogStore: targetStore,
            cloudKitTransport: freshCK,
            deviceIdentifier: "new-mac",
            deviceName: "New Mac"
        )
        migratingManager.isCloudSyncEnabled = true
        _ = try await migratingManager.sync()

        let migratedLocal = try targetStore.loadOrMigrate()
        XCTAssertEqual(migratedLocal.profiles.map(\.profile.name), ["LegacyKVSProfile"])
        XCTAssertNotNil(freshCK.storedRecord(for: .profileCatalog), "Legacy KVS catalog must be migrated into CloudKit")
        let ckDiag = migratingManager.inspectDiagnostics(ubiquityIdentityAvailable: true)
        XCTAssertEqual(ckDiag.activeTransport, .cloudKit)
    }
}
