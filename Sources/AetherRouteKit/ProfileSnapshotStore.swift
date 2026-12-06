import CryptoKit
import Foundation

public enum ProfileSnapshotReason: String, Codable, Equatable, Sendable {
    case manualEdit
    case externalEditorReload
    case subscriptionRefresh
    case overrideChange
    case rollbackBackup
}

public struct ProfileSnapshot: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let profileID: UUID
    public let createdAt: Date
    public let reason: ProfileSnapshotReason
    public let yaml: String
    public let yamlByteCount: Int
    public let note: String?

    public init(
        id: UUID = UUID(),
        profileID: UUID,
        createdAt: Date = .now,
        reason: ProfileSnapshotReason,
        yaml: String,
        note: String? = nil
    ) {
        self.id = id
        self.profileID = profileID
        self.createdAt = createdAt
        self.reason = reason
        self.yaml = yaml
        self.yamlByteCount = yaml.utf8.count
        self.note = note
    }
}

private struct ProfileSnapshotArchive: Codable, Sendable {
    var formatVersion: Int = 1
    var snapshotsByProfileID: [String: [ProfileSnapshot]] = [:]
}

private struct ProfileSnapshotEnvelope: Codable, Sendable {
    let formatVersion: Int
    let algorithm: String
    let keyID: String
    let sealedBox: Data
}

/// Encrypted local version history for profile YAML snapshots (keeps the latest
/// 5 snapshots per profile so users can safely roll back after edits or
/// subscription refreshes without leaving plaintext credentials on disk).
public struct ProfileSnapshotStore: Sendable {
    public static let maximumSnapshotsPerProfile = 5
    private static let filename = "profile-snapshots.v1.json"
    private static let keyID = "profile-master-key.v1"
    private static let purpose = "AetherRoute.ProfileSnapshots"

    public let directoryURL: URL
    private let keyStore: any ProfileKeyStoring

    public init(
        directoryURL: URL,
        keyStore: any ProfileKeyStoring = DataProtectionProfileKeyStore()
    ) {
        self.directoryURL = directoryURL
        self.keyStore = keyStore
    }

    public static func applicationGroup(
        fileManager: FileManager = .default,
        keyStore: any ProfileKeyStoring = DataProtectionProfileKeyStore()
    ) throws -> ProfileSnapshotStore {
        guard let container = fileManager.containerURL(
            forSecurityApplicationGroupIdentifier: AppConstants.appGroup
        ) else {
            throw ActiveProfileStoreError.appGroupUnavailable
        }
        let directory = container
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent("AetherRoute", isDirectory: true)
        return ProfileSnapshotStore(directoryURL: directory, keyStore: keyStore)
    }

    private var archiveURL: URL {
        directoryURL.appendingPathComponent(Self.filename)
    }

    @discardableResult
    public func recordSnapshot(
        for profileID: UUID,
        yaml: String,
        reason: ProfileSnapshotReason,
        note: String? = nil,
        createdAt: Date = .now
    ) throws -> ProfileSnapshot {
        var archive = (try? loadArchive()) ?? ProfileSnapshotArchive()
        let key = profileID.uuidString
        var list = archive.snapshotsByProfileID[key] ?? []
        let snapshot = ProfileSnapshot(
            profileID: profileID,
            createdAt: createdAt,
            reason: reason,
            yaml: yaml,
            note: note
        )
        list.insert(snapshot, at: 0)
        if list.count > Self.maximumSnapshotsPerProfile {
            list = Array(list.prefix(Self.maximumSnapshotsPerProfile))
        }
        archive.snapshotsByProfileID[key] = list
        try saveArchive(archive)
        return snapshot
    }

    public func snapshots(for profileID: UUID) throws -> [ProfileSnapshot] {
        guard FileManager.default.fileExists(atPath: archiveURL.path) else {
            return []
        }
        let archive = try loadArchive()
        return archive.snapshotsByProfileID[profileID.uuidString] ?? []
    }

    public func snapshot(id: UUID, for profileID: UUID) throws -> ProfileSnapshot? {
        try snapshots(for: profileID).first { $0.id == id }
    }

    public func deleteSnapshots(for profileID: UUID) throws {
        guard FileManager.default.fileExists(atPath: archiveURL.path) else { return }
        var archive = try loadArchive()
        archive.snapshotsByProfileID.removeValue(forKey: profileID.uuidString)
        try saveArchive(archive)
    }

    private func loadArchive() throws -> ProfileSnapshotArchive {
        let data = try Data(contentsOf: archiveURL)
        let envelope = try JSONDecoder().decode(ProfileSnapshotEnvelope.self, from: data)
        let keyData = try keyStore.loadKey(keyID: envelope.keyID)
        let symmetricKey = SymmetricKey(data: keyData)
        let sealedBox = try AES.GCM.SealedBox(combined: envelope.sealedBox)
        let plaintext = try AES.GCM.open(
            sealedBox,
            using: symmetricKey,
            authenticating: Data("\(Self.purpose)|\(envelope.keyID)".utf8)
        )
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(ProfileSnapshotArchive.self, from: plaintext)
    }

    private func saveArchive(_ archive: ProfileSnapshotArchive) throws {
        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        let keyData = try keyStore.loadOrCreateKey(keyID: Self.keyID)
        let symmetricKey = SymmetricKey(data: keyData)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let plaintext = try encoder.encode(archive)
        let sealedBox = try AES.GCM.seal(
            plaintext,
            using: symmetricKey,
            authenticating: Data("\(Self.purpose)|\(Self.keyID)".utf8)
        )
        guard let combined = sealedBox.combined else {
            throw EncryptedProfileCodecError.encryptionFailed
        }
        let envelope = ProfileSnapshotEnvelope(
            formatVersion: 1,
            algorithm: "AES-256-GCM",
            keyID: Self.keyID,
            sealedBox: combined
        )
        let encoded = try JSONEncoder().encode(envelope)
        try encoded.write(to: archiveURL, options: [.atomic])
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o600],
            ofItemAtPath: archiveURL.path
        )
        var resourceURL = archiveURL
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? resourceURL.setResourceValues(values)
    }
}
