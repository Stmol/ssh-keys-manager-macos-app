//
//  ContentView.swift
//  SSH Keys Manager
//
//  Created by Stmol on 22.04.2026.
//

import SwiftUI

struct ContentView: View {
    let model: AppModel

    var body: some View {
        AppShellView(model: model)
            .frame(
                minWidth: MainWindowMetrics.defaultSize.width,
                idealWidth: MainWindowMetrics.defaultSize.width,
                minHeight: MainWindowMetrics.defaultSize.height,
                idealHeight: MainWindowMetrics.defaultSize.height
            )
            .task {
                await model.loadKeysIfNeeded()
                await model.loadConfigIfNeeded()
            }
    }
}

#Preview {
    ContentView(model: AppModel())
}

#Preview("Empty State") {
    ContentView(model: AppModel(keys: [], configEntries: []))
        .frame(width: 960, height: 620)
}
