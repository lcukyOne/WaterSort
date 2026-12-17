//
//  WaterSortApp.swift
//  WaterSort
//

import SwiftUI

@main
struct WaterSortApp: App {
    init() {
        #if DEBUG
        // `-soundsdump`：把合成好的音效写成 wav，塞进沙盒的 Documents
        if ProcessInfo.processInfo.arguments.contains("-soundsdump") {
            let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            SoundEngine.shared.dumpSamples(to: documents)
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            GameView()
        }
    }
}