import CoreData

/// Core Data schema shared by the protected SQLite store and isolated test stores.
nonisolated enum HistorySchema {
    static func makeModel(legacy: Bool = false, version: Int = 7) -> NSManagedObjectModel {
        let model = NSManagedObjectModel()
        let profile = entity("Profile", ["account": .stringAttributeType, "name": .stringAttributeType])
        if !legacy && version >= 5 {
            let photo = NSAttributeDescription()
            photo.name = "photo"
            photo.attributeType = .binaryDataAttributeType
            photo.isOptional = true
            profile.properties.append(photo)
        }
        let record = entity("Record", [
            "title": .stringAttributeType, "category": .stringAttributeType,
            "date": .dateAttributeType, "verifiedText": .stringAttributeType,
            "digest": .binaryDataAttributeType
        ])
        if !legacy {
            let attachment = NSAttributeDescription()
            attachment.name = "attachment"
            attachment.attributeType = .binaryDataAttributeType
            attachment.isOptional = true
            record.properties.append(attachment)
        }
        if !legacy && version >= 3 {
            let tags = NSAttributeDescription()
            tags.name = "tags"
            tags.attributeType = .stringAttributeType
            tags.isOptional = true
            record.properties.append(tags)
        }
        if !legacy && version >= 6 {
            let pinned = NSAttributeDescription()
            pinned.name = "isPinned"
            pinned.attributeType = .booleanAttributeType
            pinned.defaultValue = false
            record.properties.append(pinned)
        }
        let appointment = entity("Visit", [
            "doctor": .stringAttributeType, "hospital": .stringAttributeType,
            "date": .dateAttributeType, "notes": .stringAttributeType
        ])
        if !legacy && version >= 7 {
            let destination = NSAttributeDescription()
            destination.name = "destination"
            destination.attributeType = .binaryDataAttributeType
            destination.isOptional = true
            appointment.properties.append(destination)
        }
        if !legacy && version >= 4 {
            for (entity, name, type) in [(profile, "isDependent", NSAttributeType.booleanAttributeType),
                                         (appointment, "reminderMinutes", .integer32AttributeType),
                                         (appointment, "needsFollowUp", .booleanAttributeType)] {
                let property = NSAttributeDescription()
                property.name = name
                property.attributeType = type
                property.isOptional = true
                entity.properties.append(property)
            }
        }
        connect(profile, to: record, name: "records")
        connect(profile, to: appointment, name: "visits")
        model.entities = [profile, record, appointment]
        model.versionIdentifiers = [legacy ? "MediFileV1" : "MediFileV\(version)"]
        return model
    }

    private static func entity(_ name: String, _ fields: [String: NSAttributeType]) -> NSEntityDescription {
        let entity = NSEntityDescription()
        entity.name = name
        entity.managedObjectClassName = NSStringFromClass(NSManagedObject.self)
        var attributes = fields
        attributes["id"] = .UUIDAttributeType
        entity.properties = attributes.keys.sorted().map { key in
            let property = NSAttributeDescription()
            property.name = key
            property.attributeType = attributes[key] ?? .stringAttributeType
            property.isOptional = key == "digest"
            return property
        }
        entity.uniquenessConstraints = [["id"]]
        return entity
    }

    /// Removing a profile removes only its own dependent history.
    private static func connect(_ profile: NSEntityDescription, to child: NSEntityDescription, name: String) {
        let children = NSRelationshipDescription()
        children.name = name
        children.destinationEntity = child
        children.maxCount = 0
        children.isOptional = true
        children.deleteRule = .cascadeDeleteRule
        let owner = NSRelationshipDescription()
        owner.name = "profile"
        owner.destinationEntity = profile
        owner.minCount = 1
        owner.maxCount = 1
        owner.isOptional = false
        owner.deleteRule = .nullifyDeleteRule
        owner.inverseRelationship = children
        children.inverseRelationship = owner
        profile.properties.append(children)
        child.properties.append(owner)
    }
}
