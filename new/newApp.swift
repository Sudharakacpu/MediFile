//
//  newApp.swift
//  new
//
//  Created by Sudharaka Ashen Edussooriya on 2026-07-21.
//

import SwiftUI
import CoreData

@main
struct newApp: App {
    let persistenceController = PersistenceController.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
    }
}
