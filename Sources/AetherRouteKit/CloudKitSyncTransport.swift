import CloudKit
import CryptoKit
import Foundation
import OSLog
import Security

public enum CloudSyncTransportKind: String, Equatable, Sendable {
    case cloudKit
    case kvsFallback
}

public enum CloudKitSyncRecordKind: String, CaseIterable, Equatable, Sendable {
    case profileCatalog
    case userRules
    case ruleProviders
    case preferences

    public var recordName: String {
        switch self {
        case .profileCatalog: "profile_catalog.v1"
        case .userRules: "user_rules.v1"
        case .ruleProviders: "rule_providers.v1"
        case .preferences: "preferences.v1"
        }
    }

    public var purpose: String {
        switch self {
        case .profileCatalog: "profile_catalog"
        case .userRules: "user_rules"
        case .ruleProviders: "rule_providers"
        case .preferences: "preferences"
        }
    }

    public func aadData(version: Int) -> Data {
        Data("\(version)|\(purpose)|\(recordName)".utf8)
    }
}

public struct CloudKitEncryptedRecord: Equatable, Sendable {
    public static let currentVersion = 2
    public static let recordType = "AetherSyncRecord"
    public static let inlineCiphertextThresholdBytes = 256 * 1_024

    public let version: Int
    public let kind: CloudKitSyncRecordKind
    public let updatedAtUnixMilliseconds: UInt64
    public let deviceIdentifier: String
    public let deviceName: String?
    public let sha256: String
    public let ciphertext: Data
    public let usesAssetStorage: Bool

    public var displayDeviceName: String {
        if let trimmed = deviceName?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
            return trimmed
        }
        return deviceIdentifier
    }

    public init(
        version: Int = Self.currentVersion,
        kind: CloudKitSyncRecordKind,
        updatedAtUnixMilliseconds: UInt64 = UInt64(max(0, Int64(Date().timeIntervalSince1970 * 1000))),
        deviceIdentifier: String,
        deviceName: String? = nil,
        sha256: String,
        ciphertext: Data,
        usesAssetStorage: Bool
    ) {
        self.version = version
        self.kind = kind
        self.updatedAtUnixMilliseconds = updatedAtUnixMilliseconds
        self.deviceIdentifier = deviceIdentifier
        self.deviceName = deviceName
        self.sha256 = sha256
        self.ciphertext = ciphertext
        self.usesAssetStorage = usesAssetStorage
    }

    public static func seal(
        plaintext: Data,
        kind: CloudKitSyncRecordKind,
        deviceIdentifier: String,
        deviceName: String? = nil,
        key: Data,
        updatedAtUnixMilliseconds: UInt64 = UInt64(max(0, Int64(Date().timeIntervalSince1970 * 1000))),
        inlineThresholdBytes: Int = Self.inlineCiphertextThresholdBytes
    ) throws -> CloudKitEncryptedRecord {
        guard key.count == 32 else {
            throw CloudSyncError.keychainUnavailable
        }
        let symmetricKey = SymmetricKey(data: key)
        let aad = kind.aadData(version: Self.currentVersion)
        let sealedBox: AES.GCM.SealedBox
        do {
            sealedBox = try AES.GCM.seal(plaintext, using: symmetricKey, authenticating: aad)
        } catch {
            throw CloudSyncError.encryptionFailed
        }
        guard let combined = sealedBox.combined else {
            throw CloudSyncError.encryptionFailed
        }
        let digest = SHA256.hash(data: combined).map { String(format: "%02x", $0) }.joined()
        return CloudKitEncryptedRecord(
            version: Self.currentVersion,
            kind: kind,
            updatedAtUnixMilliseconds: updatedAtUnixMilliseconds,
            deviceIdentifier: deviceIdentifier,
            deviceName: deviceName,
            sha256: digest,
            ciphertext: combined,
            usesAssetStorage: combined.count > inlineThresholdBytes
        )
    }

    public func open(using key: Data, expectedKind: CloudKitSyncRecordKind) throws -> Data {
        guard version == Self.currentVersion,
              kind == expectedKind else {
            throw CloudSyncError.catalogCorrupted
        }
        let actualSHA = SHA256.hash(data: ciphertext).map { String(format: "%02x", $0) }.joined()
        guard actualSHA.caseInsensitiveCompare(sha256) == .orderedSame else {
            throw CloudSyncError.catalogCorrupted
        }
        guard let sealedBox = try? AES.GCM.SealedBox(combined: ciphertext) else {
            throw CloudSyncError.catalogCorrupted
        }
        guard key.count == 32 else {
            throw CloudSyncError.keychainUnavailable
        }
        let aad = expectedKind.aadData(version: version)
        do {
            return try AES.GCM.open(sealedBox, using: SymmetricKey(data: key), authenticating: aad)
        } catch {
            throw CloudSyncError.decryptionFailed
        }
    }
}

public protocol CloudKitSyncTransporting: Sendable {
    var isAvailable: Bool { get }
    var unavailabilityReason: String? { get }
    func fetchRecord(kind: CloudKitSyncRecordKind) async throws -> CloudKitEncryptedRecord?
    func saveRecord(_ record: CloudKitEncryptedRecord) async throws
    func deleteRecord(kind: CloudKitSyncRecordKind) async throws
}

/// Checks whether the currently signed macOS process actually possesses the
/// `com.apple.developer.icloud-container-identifiers` entitlement containing `containerIdentifier`.
/// Calling `CKContainer(identifier:)` without this entitlement raises an uncatchable `NSException`.
public enum CloudKitEntitlementProbe: Sendable {
    @Sendable public static func hasContainerEntitlement(_ containerIdentifier: String) -> Bool {
        guard let task = SecTaskCreateFromSelf(nil) else {
            return false
        }
        guard let rawValue = SecTaskCopyValueForEntitlement(
            task,
            "com.apple.developer.icloud-container-identifiers" as CFString,
            nil
        ) else {
            return false
        }
        guard let containers = rawValue as? [String] else {
            return false
        }
        return containers.contains(containerIdentifier)
    }
}

/// Production CloudKit Private Database sync transport (`iCloud.com.aetherroute.shared`).
/// Uses `CKAsset` for payloads exceeding 256 KB to bypass the 980 KB KVS ceiling,
/// and strictly guards `CKContainer(identifier:)` behind `CloudKitEntitlementProbe`.
public final class CloudKitSyncTransport: CloudKitSyncTransporting, @unchecked Sendable {
    public static let defaultContainerIdentifier = "iCloud.com.aetherroute.shared"

    private static let logger = AppLog.logger(category: AppLog.Category.cloudSync)

    private enum FieldKey {
        static let version = "version"
        static let purpose = "purpose"
        static let updatedAtMs = "updatedAtMs"
        static let deviceIdentifier = "deviceIdentifier"
        static let deviceName = "deviceName"
        static let sha256 = "sha256"
        static let inlineCiphertext = "inlineCiphertext"
        static let payloadAsset = "payloadAsset"
    }

    public let containerIdentifier: String
    public let isAvailable: Bool
    public let unavailabilityReason: String?

    private let containerLock = NSLock()
    private var cachedContainer: CKContainer?

    public init(
        containerIdentifier: String = CloudKitSyncTransport.defaultContainerIdentifier,
        entitlementChecker: @Sendable (String) -> Bool = CloudKitEntitlementProbe.hasContainerEntitlement
    ) {
        self.containerIdentifier = containerIdentifier
        if entitlementChecker(containerIdentifier) {
            self.isAvailable = true
            self.unavailabilityReason = nil
        } else {
            self.isAvailable = false
            self.unavailabilityReason =
                "CloudKit container \(containerIdentifier) is not present in this build's Provisioning Profile entitlements; using iCloud Key-Value Store fallback."
        }
    }

    private func privateDatabase() throws -> CKDatabase {
        guard isAvailable else {
            throw CloudSyncError.cloudUnavailable
        }
        let container: CKContainer = containerLock.withLock {
            if let existing = cachedContainer {
                return existing
            }
            let created = CKContainer(identifier: containerIdentifier)
            cachedContainer = created
            return created
        }
        return container.privateCloudDatabase
    }

    public func fetchRecord(kind: CloudKitSyncRecordKind) async throws -> CloudKitEncryptedRecord? {
        let database = try privateDatabase()
        let recordID = CKRecord.ID(recordName: kind.recordName)
        do {
            let ckRecord = try await database.record(for: recordID)
            return Self.decode(ckRecord: ckRecord, expectedKind: kind)
        } catch let ckError as CKError where ckError.code == .unknownItem {
            return nil
        } catch let ckError as CKError where ckError.code == .notAuthenticated || ckError.code == .accountTemporarilyUnavailable {
            throw CloudSyncError.cloudUnavailable
        }
    }

    public func saveRecord(_ record: CloudKitEncryptedRecord) async throws {
        let database = try privateDatabase()
        let recordID = CKRecord.ID(recordName: record.kind.recordName)
        let ckRecord = CKRecord(recordType: CloudKitEncryptedRecord.recordType, recordID: recordID)

        ckRecord[FieldKey.version] = NSNumber(value: Int64(record.version))
        ckRecord[FieldKey.purpose] = record.kind.purpose as NSString
        ckRecord[FieldKey.updatedAtMs] = NSNumber(value: Int64(bitPattern: record.updatedAtUnixMilliseconds))
        ckRecord[FieldKey.deviceIdentifier] = record.deviceIdentifier as NSString
        ckRecord[FieldKey.deviceName] = (record.deviceName ?? record.deviceIdentifier) as NSString
        ckRecord[FieldKey.sha256] = record.sha256 as NSString

        var tempAssetURL: URL?
        defer {
            if let tempAssetURL {
                try? FileManager.default.removeItem(at: tempAssetURL)
            }
        }

        if record.usesAssetStorage || record.ciphertext.count > CloudKitEncryptedRecord.inlineCiphertextThresholdBytes {
            let fileURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("aether-ck-asset-\(UUID().uuidString).bin", isDirectory: false)
            try record.ciphertext.write(to: fileURL, options: [.atomic])
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
            tempAssetURL = fileURL
            ckRecord[FieldKey.inlineCiphertext] = nil
            ckRecord[FieldKey.payloadAsset] = CKAsset(fileURL: fileURL)
        } else {
            ckRecord[FieldKey.inlineCiphertext] = record.ciphertext as NSData
            ckRecord[FieldKey.payloadAsset] = nil
        }

        do {
            let (saveResults, _) = try await database.modifyRecords(
                saving: [ckRecord],
                deleting: [],
                savePolicy: .allKeys,
                atomically: true
            )
            if let result = saveResults[recordID], case let .failure(error) = result {
                throw error
            }
        } catch let ckError as CKError where ckError.code == .notAuthenticated || ckError.code == .accountTemporarilyUnavailable {
            throw CloudSyncError.cloudUnavailable
        }
    }

    public func deleteRecord(kind: CloudKitSyncRecordKind) async throws {
        let database = try privateDatabase()
        let recordID = CKRecord.ID(recordName: kind.recordName)
        do {
            _ = try await database.deleteRecord(withID: recordID)
        } catch let ckError as CKError where ckError.code == .unknownItem {
            return
        }
    }

    private static func decode(ckRecord: CKRecord, expectedKind: CloudKitSyncRecordKind) -> CloudKitEncryptedRecord? {
        guard let versionNumber = ckRecord[FieldKey.version] as? NSNumber,
              let purpose = ckRecord[FieldKey.purpose] as? String,
              purpose == expectedKind.purpose,
              let updatedAtNumber = ckRecord[FieldKey.updatedAtMs] as? NSNumber,
              let deviceIdentifier = ckRecord[FieldKey.deviceIdentifier] as? String,
              let sha256 = ckRecord[FieldKey.sha256] as? String else {
            return nil
        }

        let deviceName = ckRecord[FieldKey.deviceName] as? String
        let ciphertext: Data
        let usesAsset: Bool
        if let asset = ckRecord[FieldKey.payloadAsset] as? CKAsset,
           let fileURL = asset.fileURL,
           let assetData = try? Data(contentsOf: fileURL) {
            ciphertext = assetData
            usesAsset = true
        } else if let inlineData = ckRecord[FieldKey.inlineCiphertext] as? Data {
            ciphertext = inlineData
            usesAsset = false
        } else {
            return nil
        }

        return CloudKitEncryptedRecord(
            version: versionNumber.intValue,
            kind: expectedKind,
            updatedAtUnixMilliseconds: UInt64(bitPattern: updatedAtNumber.int64Value),
            deviceIdentifier: deviceIdentifier,
            deviceName: deviceName,
            sha256: sha256,
            ciphertext: ciphertext,
            usesAssetStorage: usesAsset
        )
    }
}
