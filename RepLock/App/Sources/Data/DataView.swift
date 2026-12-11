import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import RepLockCore

/// Settings > Backup and export: weekly backups, JSON/CSV export and import.
struct DataView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @State private var showImporter = false
    @State private var message: String?
    @State private var backups: [URL] = []

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section {
                Toggle("Back up every week", isOn: $settings.autoBackups)
                Button("Back up now", systemImage: "externaldrive.badge.checkmark") {
                    do {
                        try BackupManager.backUpNow(context: context, settings: settings)
                        message = "Backup saved."
                    } catch {
                        message = "Backup failed: \(error.localizedDescription)"
                    }
                    backups = BackupManager.existingBackups()
                }
                if let last = settings.lastBackupAt {
                    LabeledContent("Last backup", value: last.formatted(.relative(presentation: .named)))
                }
            } header: {
                Text("Automatic backups")
            } footer: {
                Text("Saved in the Files app under On My iPhone > RepLock > Backups. The newest 8 are kept. To keep copies in iCloud Drive, share one there.")
            }

            if !backups.isEmpty {
                Section("Backups on this iPhone") {
                    ForEach(backups, id: \.self) { url in
                        ShareLink(item: url) {
                            Label(url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: BackupPolicy.filePrefix, with: ""),
                                  systemImage: "doc")
                        }
                    }
                }
            }

            Section {
                ExportButton(title: "Export everything (JSON)", systemImage: "square.and.arrow.up") {
                    try BackupManager.exportFile(json: true, context: context)
                }
                ExportButton(title: "Export sets (CSV)", systemImage: "tablecells") {
                    try BackupManager.exportFile(json: false, context: context)
                }
                Button("Import JSON or CSV", systemImage: "square.and.arrow.down") { showImporter = true }
            } header: {
                Text("Export and import")
            } footer: {
                Text("JSON restores everything: templates, programs, workouts, exercises and body weight. CSV has one row per set and opens in any spreadsheet. Importing adds what's missing and skips what's already here.")
            }
        }
        .navigationTitle("Backup and export")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { backups = BackupManager.existingBackups() }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json, .commaSeparatedText]) { result in
            switch result {
            case let .success(url):
                do {
                    message = try BackupManager.importFile(at: url, context: context).summary
                } catch {
                    message = error.localizedDescription
                }
            case let .failure(error):
                message = error.localizedDescription
            }
        }
        .alert("RepLock", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message ?? "")
        }
    }
}

/// Builds the file when tapped, then offers the share sheet.
private struct ExportButton: View {
    let title: String
    let systemImage: String
    let make: () throws -> URL
    @State private var url: URL?
    @State private var failed = false

    var body: some View {
        if let url {
            ShareLink(item: url) {
                Label("Share \(url.lastPathComponent)", systemImage: systemImage)
            }
        } else {
            Button(title, systemImage: systemImage) {
                do { url = try make() } catch { failed = true }
            }
            .alert("Export failed", isPresented: $failed) { Button("OK", role: .cancel) {} }
        }
    }
}
