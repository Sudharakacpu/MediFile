import CoreData
import CryptoKit

/// Each instance serializes writes to one store. Managed objects never leave their context.
actor HistoryStore: RecordRepository {
    private let url: URL?
    private var context: NSManagedObjectContext?

    /// Pass nil for an in-memory store. Use a separate store for synthetic data.
    init(url: URL?) {
        self.url = url
    }

    private func open() throws -> NSManagedObjectContext {
        if let context { return context }
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: HistorySchema.makeModel())
        if let url {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                attributes: [.protectionKey: FileProtectionType.complete]
            )
            try HistorySchema.migrateIfNeeded(url, coordinator: coordinator)
            try coordinator.addPersistentStore(
                ofType: NSSQLiteStoreType, configurationName: nil, at: url,
                options: [NSPersistentStoreFileProtectionKey: FileProtectionType.complete,
                          NSMigratePersistentStoresAutomaticallyOption: true,
                          NSInferMappingModelAutomaticallyOption: true]
            )
        } else {
            try coordinator.addPersistentStore(ofType: NSInMemoryStoreType, configurationName: nil, at: nil)
        }
        let context = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        self.context = context
        return context
    }

    /// Commit the entire operation or discard every pending change on failure.
    private func transaction<T: Sendable>(_ body: (NSManagedObjectContext) throws -> T) throws -> T {
        let context = try open()
        return try context.performAndWait {
            defer { context.reset() }
            let result = try body(context)
            if context.hasChanges { try context.save() }
            return result
        }
    }

    func create(_ member: FamilyMember, initial: MedicalHistory? = nil) throws {
        try transaction { context in
            guard !member.scope.accountID.isEmpty, !member.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { throw MediFileError.invalidInput }
            if try Self.profile(member.scope, context) != nil { return }
            let profile = NSEntityDescription.insertNewObject(forEntityName: "Profile", into: context)
            profile.setValuesForKeys(["account": member.scope.accountID, "id": member.id, "name": member.name, "isDependent": member.isDependent])
            if let initial {
                for record in initial.records {
                    guard record.scope == member.scope else { throw MediFileError.invalidInput }
                    try Self.write(record, profile, context)
                }
                for visit in initial.appointments {
                    guard visit.scope == member.scope else { throw MediFileError.invalidInput }
                    try Self.write(visit, profile, context)
                }
            }
        }
    }

    func rename(_ scope: ProfileScope, to name: String, photo: Data? = nil, updatePhoto: Bool = false) throws {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { throw MediFileError.invalidInput }
        try transaction { context in
            let owner = try Self.owner(scope, context)
            owner.setValue(value, forKey: "name")
            if updatePhoto { owner.setValue(photo, forKey: "photo") }
        }
    }

    func members(account: String) throws -> [FamilyMember] {
        try transaction { context in
            let request = NSFetchRequest<NSManagedObject>(entityName: "Profile")
            request.predicate = NSPredicate(format: "account == %@", account)
            request.sortDescriptors = [NSSortDescriptor(key: "name", ascending: true)]
            return try context.fetch(request).map {
                FamilyMember(scope: ProfileScope(accountID: account, profileID: try $0.field("id")),
                             name: try $0.field("name"), isDependent: $0.value(forKey: "isDependent") as? Bool ?? false,
                             photo: $0.value(forKey: "photo") as? Data)
            }
        }
    }

    func history(for scope: ProfileScope) async throws -> MedicalHistory {
        try transaction { context in
            let profile = try Self.owner(scope, context)
            let records = try Self.children("Record", profile, context).map { row in
                guard let category = RecordCategory(rawValue: try row.field("category")) else {
                    throw MediFileError.corruptStore
                }
                return MedicalRecord(id: try row.field("id"), scope: scope, title: try row.field("title"),
                                     category: category, date: try row.field("date"),
                                     verifiedText: try row.field("verifiedText"),
                                     fileDigest: row.value(forKey: "digest") as? Data,
                                     tags: row.value(forKey: "tags") as? String ?? "",
                                     isPinned: row.value(forKey: "isPinned") as? Bool ?? false)
            }
            let visits = try Self.children("Visit", profile, context).map { row in
                Appointment(id: try row.field("id"), scope: scope, doctor: try row.field("doctor"),
                            hospital: try row.field("hospital"), date: try row.field("date"),
                            notes: try row.field("notes"),
                            reminderMinutes: row.value(forKey: "reminderMinutes") as? Int,
                            needsFollowUp: row.value(forKey: "needsFollowUp") as? Bool ?? false,
                            destination: (row.value(forKey: "destination") as? Data).flatMap {
                                try? JSONDecoder().decode(HospitalPin.self, from: $0)
                            })
            }
            return MedicalHistory(records: records, appointments: visits)
        }
    }

    func save(_ record: MedicalRecord, file: Data? = nil) throws {
        try persist(record, file: file, replacingAttachment: false)
    }

    func persist(_ record: MedicalRecord, file: Data?, replacingAttachment: Bool) throws {
        var value = record
        // Never trust a digest supplied by an editor. Metadata-only edits retain the stored hash.
        value.fileDigest = nil
        if let file {
            guard !file.isEmpty else { throw MediFileError.invalidInput }
            value.fileDigest = Data(SHA256.hash(data: file))
        }
        try transaction { context in
            let owner = try Self.owner(value.scope, context)
            try Self.write(value, owner, context)
            if file != nil || replacingAttachment {
                let row = try Self.find("Record", value.id, owner, context)
                guard let row else { throw MediFileError.itemUnavailable }
                row.setValue(file, forKey: "attachment")
                row.setValue(value.fileDigest, forKey: "digest")
            }
        }
    }

    func attachment(for id: UUID, scope: ProfileScope) throws -> Data {
        try transaction { context in
            let owner = try Self.owner(scope, context)
            guard let row = try Self.find("Record", id, owner, context),
                  let data = row.value(forKey: "attachment") as? Data else {
                throw MediFileError.itemUnavailable
            }
            return data
        }
    }

    /// Update only local presentation state, preserving attachments and synced fields.
    func setPinned(_ pinned: Bool, id: UUID, scope: ProfileScope) throws {
        try transaction { context in
            let owner = try Self.owner(scope, context)
            guard let row = try Self.find("Record", id, owner, context) else {
                throw MediFileError.itemUnavailable
            }
            row.setValue(pinned, forKey: "isPinned")
        }
    }

    func removeRecord(_ id: UUID, scope: ProfileScope) throws {
        try delete(.record(id), for: scope)
    }

    func save(_ visit: Appointment) throws {
        try transaction { context in
            try Self.write(visit, Self.owner(visit.scope, context), context)
        }
    }

    enum Item: Sendable { case record(UUID), visit(UUID), profile }

    func delete(_ item: Item, for scope: ProfileScope) throws {
        try transaction { context in
            let profile = try Self.owner(scope, context)
            let target: NSManagedObject?
            switch item {
            case .profile: target = profile
            case .record(let id): target = try Self.find("Record", id, profile, context)
            case .visit(let id): target = try Self.find("Visit", id, profile, context)
            }
            guard let target else { throw MediFileError.itemUnavailable }
            context.delete(target)
        }
    }
}

private extension NSManagedObject {
    nonisolated func field<T>(_ key: String) throws -> T {
        guard let value = value(forKey: key) as? T else { throw MediFileError.corruptStore }
        return value
    }
}

private extension HistoryStore {
    nonisolated static func profile(_ scope: ProfileScope, _ context: NSManagedObjectContext) throws -> NSManagedObject? {
        let request = NSFetchRequest<NSManagedObject>(entityName: "Profile")
        request.predicate = NSPredicate(format: "account == %@ AND id == %@", scope.accountID, scope.profileID as NSUUID)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    nonisolated static func owner(_ scope: ProfileScope, _ context: NSManagedObjectContext) throws -> NSManagedObject {
        guard let profile = try profile(scope, context) else { throw MediFileError.profileUnavailable }
        return profile
    }

    nonisolated static func children(_ entity: String, _ profile: NSManagedObject, _ context: NSManagedObjectContext) throws -> [NSManagedObject] {
        let request = NSFetchRequest<NSManagedObject>(entityName: entity)
        request.predicate = NSPredicate(format: "profile == %@", profile)
        request.sortDescriptors = [NSSortDescriptor(key: "date", ascending: false)]
        return try context.fetch(request)
    }

    nonisolated static func find(_ entity: String, _ id: UUID, _ profile: NSManagedObject,
                     _ context: NSManagedObjectContext) throws -> NSManagedObject? {
        let request = NSFetchRequest<NSManagedObject>(entityName: entity)
        request.predicate = NSPredicate(format: "profile == %@ AND id == %@", profile, id as NSUUID)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    nonisolated static func write(_ record: MedicalRecord, _ profile: NSManagedObject, _ context: NSManagedObjectContext) throws {
        guard !record.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw MediFileError.invalidInput
        }
        if let digest = record.fileDigest {
            let request = NSFetchRequest<NSManagedObject>(entityName: "Record")
            request.predicate = NSPredicate(format: "profile == %@ AND digest == %@ AND id != %@",
                                            profile, digest as NSData, record.id as NSUUID)
            guard try context.count(for: request) == 0 else { throw MediFileError.duplicateFile }
        }
        let row = try find("Record", record.id, profile, context)
            ?? NSEntityDescription.insertNewObject(forEntityName: "Record", into: context)
        row.setValuesForKeys(["profile": profile, "id": record.id, "title": record.title,
                              "category": record.category.rawValue, "date": record.date,
                              "verifiedText": record.verifiedText, "tags": record.tags])
        if let digest = record.fileDigest { row.setValue(digest, forKey: "digest") }
    }

    nonisolated static func write(_ visit: Appointment, _ profile: NSManagedObject, _ context: NSManagedObjectContext) throws {
        guard !visit.doctor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw MediFileError.invalidInput
        }
        let row = try find("Visit", visit.id, profile, context)
            ?? NSEntityDescription.insertNewObject(forEntityName: "Visit", into: context)
        row.setValuesForKeys(["profile": profile, "id": visit.id, "doctor": visit.doctor,
                              "hospital": visit.hospital, "date": visit.date, "notes": visit.notes,
                              "needsFollowUp": visit.needsFollowUp])
        row.setValue(try visit.destination.map { try JSONEncoder().encode($0) }, forKey: "destination")
        row.setValue(visit.reminderMinutes, forKey: "reminderMinutes")
    }
}
