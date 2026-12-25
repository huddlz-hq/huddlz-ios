//
//  HuddlzApp.swift
//  Huddlz
//
//  Created by Micah Woods on 9/6/26.
//

import SwiftUI

@main
struct HuddlzApp: App {
    @UIApplicationDelegateAdaptor private var delegate: NotificationsAppDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(delegate.notifications)
        }
    }
}
