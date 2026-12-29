import AetherRouteKit
import Foundation

/// Standalone observable coordinator for imported external ecosystem modules
/// (Surge `.sgmodule`, Stash `.stoverride`) and structured migration reports
/// (sing-box JSON, full Surge `.conf`). Keeps `TunnelManager` lean and focused.
@MainActor
final class ExternalEcosystemCoordinator: ObservableObject {
    static let shared = ExternalEcosystemCoordinator()

    @Published private(set) var modules: [ImportedEcosystemModule] = []
    @Published var latestMigrationReport: ImportMigrationReport?
    @Published var statusMessage: String?
    @Published var statusIsError = false

    private let store: ExternalEcosystemModuleStore?

    init(store: ExternalEcosystemModuleStore? = try? ExternalEcosystemModuleStore.applicationGroup()) {
        self.store = store
        if let store {
            self.modules = store.load()
        }
    }

    func importModuleFileAsync(from url: URL) {
        let store = self.store
        let existingModules = self.modules
        Task { [weak self] in
            do {
                let outcome = try await Task.detached(priority: .userInitiated) {
                    () throws -> (module: ImportedEcosystemModule?, report: ImportMigrationReport?, status: String, isError: Bool, updated: [ImportedEcosystemModule]?) in
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer {
                        if accessed { url.stopAccessingSecurityScopedResource() }
                    }
                    let data = try Data(contentsOf: url, options: [.mappedIfSafe])
                    guard let text = String(data: data, encoding: .utf8) else {
                        return (nil, nil, AppLocalization.string("The selected file is not valid UTF-8 text."), true, nil)
                    }
                    let fallbackName = url.deletingPathExtension().lastPathComponent
                    let ext = url.pathExtension.lowercased()
                    let module: ImportedEcosystemModule
                    switch ExternalEcosystemImporter.detectFormat(text: text, fileExtension: ext) {
                    case .surgeModule:
                        module = try ExternalEcosystemImporter.parseSurgeModule(text, fallbackName: fallbackName)
                    case .stashOverride:
                        module = try ExternalEcosystemImporter.parseStashOverride(text, fallbackName: fallbackName)
                    case .surgeConf:
                        let converted = try ExternalEcosystemImporter.convertSurgeConfig(text)
                        if let extracted = converted.extractedModule {
                            module = extracted
                        } else {
                            return (nil, converted.report, AppLocalization.string("Use Import Profile to import a full Surge configuration."), false, nil)
                        }
                    default:
                        throw ExternalEcosystemImportError.invalidFormat(
                            AppLocalization.string("Expected a Surge .sgmodule or Stash .stoverride file.")
                        )
                    }
                    var next = existingModules
                    next.removeAll { $0.name.caseInsensitiveCompare(module.name) == .orderedSame }
                    next.insert(module, at: 0)
                    try store?.save(next)
                    return (module, module.report, AppLocalization.format("Imported module %@.", module.name), false, next)
                }.value
                guard let self else { return }
                if let updated = outcome.updated {
                    self.modules = updated
                }
                if let report = outcome.report {
                    self.latestMigrationReport = report
                }
                self.statusMessage = outcome.status
                self.statusIsError = outcome.isError
            } catch {
                guard let self else { return }
                self.statusMessage = error.localizedDescription
                self.statusIsError = true
            }
        }
    }

    @discardableResult
    func importModuleFile(from url: URL) -> ImportedEcosystemModule? {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }
        do {
            let data = try Data(contentsOf: url, options: [.mappedIfSafe])
            guard let text = String(data: data, encoding: .utf8) else {
                statusMessage = AppLocalization.string("The selected file is not valid UTF-8 text.")
                statusIsError = true
                return nil
            }
            let fallbackName = url.deletingPathExtension().lastPathComponent
            let ext = url.pathExtension.lowercased()
            let module: ImportedEcosystemModule
            switch ExternalEcosystemImporter.detectFormat(text: text, fileExtension: ext) {
            case .surgeModule:
                module = try ExternalEcosystemImporter.parseSurgeModule(text, fallbackName: fallbackName)
            case .stashOverride:
                module = try ExternalEcosystemImporter.parseStashOverride(text, fallbackName: fallbackName)
            case .surgeConf:
                let converted = try ExternalEcosystemImporter.convertSurgeConfig(text)
                if let extracted = converted.extractedModule {
                    module = extracted
                } else {
                    latestMigrationReport = converted.report
                    statusMessage = AppLocalization.string("Use Import Profile to import a full Surge configuration.")
                    statusIsError = false
                    return nil
                }
            default:
                throw ExternalEcosystemImportError.invalidFormat(
                    AppLocalization.string("Expected a Surge .sgmodule or Stash .stoverride file.")
                )
            }

            modules.removeAll { $0.name.caseInsensitiveCompare(module.name) == .orderedSame }
            modules.insert(module, at: 0)
            try store?.save(modules)
            latestMigrationReport = module.report
            statusMessage = AppLocalization.format("Imported module %@.", module.name)
            statusIsError = false
            return module
        } catch {
            statusMessage = error.localizedDescription
            statusIsError = true
            return nil
        }
    }

    func toggleModule(id: UUID) {
        guard let idx = modules.firstIndex(where: { $0.id == id }) else { return }
        modules[idx].isEnabled.toggle()
        try? store?.save(modules)
    }

    func removeModule(id: UUID) {
        modules.removeAll { $0.id == id }
        try? store?.save(modules)
    }

    func presentMigrationReport(_ report: ImportMigrationReport) {
        latestMigrationReport = report
    }

    func dismissMigrationReport() {
        latestMigrationReport = nil
    }
}
