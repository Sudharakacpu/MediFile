import CoreData

extension HistorySchema {
    /// Programmatic models need an explicit source model for existing Phase 3 stores.
    nonisolated static func migrateIfNeeded(_ url: URL, coordinator: NSPersistentStoreCoordinator) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(
            ofType: NSSQLiteStoreType, at: url
        )
        let destination = coordinator.managedObjectModel
        guard !destination.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata) else { return }
        let candidates = [makeModel(legacy: true), makeModel(version: 2), makeModel(version: 3), makeModel(version: 4), makeModel(version: 5), makeModel(version: 6)]
        guard let source = candidates.first(where: {
            $0.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata)
        }) else {
            throw MediFileError.corruptStore
        }
        let mapping = try NSMappingModel.inferredMappingModel(forSourceModel: source, destinationModel: destination)
        let directory = url.deletingLastPathComponent().appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.complete])
        defer { try? FileManager.default.removeItem(at: directory) }
        let temporary = directory.appending(path: "History.sqlite")
        let options = [NSPersistentStoreFileProtectionKey: FileProtectionType.complete]
        let manager = NSMigrationManager(sourceModel: source, destinationModel: destination)
        try manager.migrateStore(from: url, sourceType: NSSQLiteStoreType, options: nil,
                                 with: mapping, toDestinationURL: temporary,
                                 destinationType: NSSQLiteStoreType, destinationOptions: options)
        try coordinator.replacePersistentStore(at: url, destinationOptions: options,
                                                withPersistentStoreFrom: temporary,
                                                sourceOptions: options, ofType: NSSQLiteStoreType)
    }
}
