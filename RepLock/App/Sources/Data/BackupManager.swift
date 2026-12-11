import Foundation
import SwiftData
import RepLockCore

/// Writes JSON backups to Documents/Backups (On My iPhone > RepLock > Backups in Files), weekly and on demand,
/// and builds export files for sharing.
@MainActor
enum BackupManager {
    static var folder: URL {
        URL.documentsDirectory.appending(path: "Backups", directoryHint: .isDirectory)
    }

    /// Runs the weekly backup if it's due. Call when the app becomes active.
    static func runIfDue(context: ModelContext, settings: AppSettings = .shared, now: Date = .now) {
        guard settings.autoBackups, BackupPolicy.isDue(lastBackup: settings.lastBackupAt, now: now) else { return }
        // Nothing worth saving yet on a fresh install.
        guard !HistoryRepository(context: context).finishedWorkouts(limit: 1).isEmpty
                || !TemplateRepository(context: context).allTemplates().isEmpty else { return }
        _ = try? backUpNow(context: context, settings: settings, now: now)
    }

    @discardableResult
    static func backUpNow(context: ModelContext, settings: AppSettings = .shared, now: Date = .now) throws -> URL {
        let data = try BackupService(context: context).makeBackup(now: now).encoded()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: BackupPolicy.fileName(for: now))
        try data.write(to: url, options: .atomic)
        settings.lastBackupAt = now
        prune()
        return url
    }

    static func existingBackups() -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path())) ?? []
        return names.filter { $0.hasPrefix(BackupPolicy.filePrefix) }.sorted(by: >).map { folder.appending(path: $0) }
    }

    private static func prune() {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path())) ?? []
        for name in BackupPolicy.filesToDelete(names) {
            try? FileManager.default.removeItem(at: folder.appending(path: name))
        }
    }

    /// A fresh export file in the temporary folder, for ShareLink.
    static func exportFile(json: Bool, context: ModelContext, now: Date = .now) throws -> URL {
        let service = BackupService(context: context)
        let day = now.formatted(.iso8601.year().month().day())
        let url = FileManager.default.temporaryDirectory.appending(path: json ? "RepLock-\(day).json" : "RepLock-sets-\(day).csv")
        let data = json ? try service.makeBackup(now: now).encoded() : Data(SetCSV.write(service.csvRows()).utf8)
        try data.write(to: url, options: .atomic)
        return url
    }

    /// Imports a .json backup or a .csv of sets.
    static func importFile(at url: URL, context: ModelContext) throws -> ImportReport {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let service = BackupService(context: context)
        if url.pathExtension.lowercased() == "csv" {
            guard let text = String(data: data, encoding: .utf8) else { throw BackupError.unreadable }
            return service.importCSV(try SetCSV.read(text))
        }
        do {
            return service.importBackup(try RepLockBackup.decode(data))
        } catch let error as BackupError {
            throw error
        } catch {
            throw BackupError.unreadable
        }
    }
}
