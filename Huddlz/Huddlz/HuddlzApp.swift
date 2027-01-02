//
//  HuddlzApp.swift
//  Huddlz
//
//  Created by Micah Woods on 9/6/26.
//

import SwiftUI

@main
struct HuddlzApp: App {
    init() {
        // The usual gray spinner fades into the bright ground at the top of the tabs.
        UIRefreshControl.appearance().tintColor = UIColor(HuddlStyle.onGround)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
