#if canImport(SwiftData)
import Foundation
import SwiftData
import os

/// Builds the one SwiftData container shared by the app, the widget extension and the intents.
public enum RepLockStore {
    static let log = Logger(subsystem: "RepLockCore", category: "Store")

    /// The App Group store. Falls back to the app's own sandbox if the App Group is not configured,
    /// and to an in-memory store as a last resort so the app still launches (and logs why).
    public static let shared: ModelContainer = {
        do {
            return try makeContainer()
        } catch {
            log.fault("Persistent store failed to open: \(String(describing: error), privacy: .public)")
            do {
                return try makeContainer(inMemory: true)
            } catch {
                fatalError("RepLock could not create even an in-memory store: \(error)")
            }
        }
    }()

    public static var schema: Schema { Schema(versionedSchema: RepLockSchemaV1.self) }

    /// URL of the store file inside the App Group, or nil if the group is unavailable.
    public static var appGroupStoreURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: RepLockConstants.appGroupID)?
            .appending(path: "Library/Application Support", directoryHint: .isDirectory)
            .appending(path: RepLockConstants.storeFileName, directoryHint: .notDirectory)
    }

    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration(
                "RepLock",
                schema: schema,
                isStoredInMemoryOnly: true,
                allowsSave: true,
                groupContainer: .none,
                cloudKitDatabase: .none
            )
        } else if let url = appGroupStoreURL {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            configuration = ModelConfiguration("RepLock", schema: schema, url: url, allowsSave: true, cloudKitDatabase: .none)
        } else {
            log.error("App Group \(RepLockConstants.appGroupID, privacy: .public) unavailable; using the app sandbox store")
            configuration = ModelConfiguration(
                "RepLock",
                schema: schema,
                isStoredInMemoryOnly: false,
                allowsSave: true,
                groupContainer: .none,
                cloudKitDatabase: .none
            )
        }
        return try ModelContainer(for: schema, migrationPlan: RepLockMigrationPlan.self, configurations: [configuration])
    }
}
#endif
