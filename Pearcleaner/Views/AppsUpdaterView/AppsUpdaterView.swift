//
//  AppsUpdaterView.swift
//  Pearcleaner
//
//  Created by Alin Lupascu on 10/13/25.
//

import SwiftUI
import AlinFoundation

struct AppsUpdaterView: View {
    @EnvironmentObject var updateManager: UpdateManager
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var updater: Updater
    @Environment(\.colorScheme) var colorScheme
    @ObservedObject private var consoleManager = GlobalConsoleManager.shared
    @State private var searchText = ""
    @State private var hiddenSidebar: Bool = false
    @State private var selectedApp: UpdateableApp? = nil
    @AppStorage("settings.interface.scrollIndicators") private var scrollIndicators: Bool = false
    @AppStorage("settings.interface.animationEnabled") private var animationEnabled: Bool = true
    @AppStorage("settings.updater.sources") private var sourcesData: Data = UpdaterSourcesSettings.defaultEncoded()
    @AppStorage("settings.updater.display") private var displayData: Data = UpdaterDisplaySettings.defaultEncoded()
    @AppStorage("settings.interface.startupView") private var startupView: Int = CurrentPage.applications.rawValue

    @State private var choosingApps = false
    @State private var checkPaths = Set<URL>()

    // Computed properties for convenient access
    private var sources: UpdaterSourcesSettings {
        get {
            UpdaterSourcesSettings.decode(from: sourcesData)
        }
        set {
            sourcesData = newValue.encode()
        }
    }

    private var display: UpdaterDisplaySettings {
        get {
            UpdaterDisplaySettings.decode(from: displayData)
        }
        set {
            displayData = newValue.encode()
        }
    }

    // Collect all apps across all sources (exclude unsupported and current apps - they can't/don't need updates)
    private var allApps: [UpdateableApp] {
        updateManager.updatesBySource.values.flatMap { $0 }.filter { $0.source != .unsupported && $0.source != .current }
    }

    // Count selected apps across all sources
    private var selectedAppsCount: Int {
        allApps.filter { $0.isSelectedForUpdate }.count
    }


    // Sidebar categories
    private var sidebarCategories: [(String, (UpdateableApp) -> Bool, Bool, Bool)] {
        var cats: [(String, (UpdateableApp) -> Bool, Bool, Bool)] = []
        if sources.appStore.enabled {
            cats.append(("App Store", { $0.source == .appStore }, true, updateManager.scanningSources.contains(.appStore)))
        }
        if sources.sparkle.enabled {
            cats.append(("Sparkle", { $0.source == .sparkle }, true, updateManager.scanningSources.contains(.sparkle)))
        }
        // Show Current category if enabled
        if display.showCurrent {
            cats.append(("Current", { $0.source == .current }, false, false))
        }
        // Show Unsupported if enabled
        if display.showUnsupported {
            cats.append(("Unsupported", { $0.source == .unsupported }, false, false))
        }
        return cats
    }

    // All updateable apps for sidebar
    private var allUpdateableApps: [UpdateableApp] {
        updateManager.updatesBySource.values.flatMap { $0 }
    }

    var body: some View {
        ZStack {
            SidebarDetailLayout {
                GenericSidebarListView(
                    items: allUpdateableApps,
                    categories: sidebarCategories,
                    searchText: $searchText,
                    emptyMessage: updateManager.lastScanDate == nil ? "Choose Check Selected or Check All to look for updates" : "No results to display",
                    noResultsMessage: "No matching apps",
                    isLoading: updateManager.isScanning,
                    loadingMessage: "Loading.."
                ) { app in
                    UpdateRowViewSidebar(
                        app: app,
                        isSelected: selectedApp?.id == app.id,
                        onTap: {
                            if selectedApp?.id == app.id {
                                // Deselect if tapping the same app
                                selectedApp = nil
                            } else {
                                // Select new app
                                selectedApp = app
                            }
                        }
                    )
                }
            } detail: {
                Group {
                    if let app = selectedApp {
                        UpdateDetailView(appId: app.id)
                    } else {
                        VStack {
                            Spacer()
                            Text("Select an app to view details")
                                .foregroundStyle(ThemeColors.shared(for: colorScheme).secondaryText)
                                .font(.title2)
                            Spacer()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .onChange(of: allUpdateableApps) { newApps in
                // Auto-clear selectedApp if it no longer exists in the updates list
                if let selected = selectedApp,
                   !newApps.contains(where: { $0.id == selected.id }) {
                    selectedApp = nil
                }
            }
            .opacity(hiddenSidebar ? 0.5 : 1)

            UpdaterDetailsSidebar(
                hiddenSidebar: $hiddenSidebar,
                sources: Binding(
                    get: { self.sources },
                    set: { newValue in
                        self.sourcesData = newValue.encode()
                    }
                ),
                display: Binding(
                    get: { self.display },
                    set: { newValue in
                        self.displayData = newValue.encode()
                    }
                )
            )
        }
        .animation(animationEnabled ? .spring(response: 0.35, dampingFraction: 0.8) : .none, value: hiddenSidebar)
        .transition(.opacity)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("UpdaterViewShouldRefresh"))) { _ in
            startCheck()
        }
        .toolbar {
//            TahoeToolbarItem(placement: .navigation) {
//                HStack {
//                    VStack(alignment: .leading) {
//                        Text("Updater")
//                            .foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText)
//                            .font(.title2)
//                            .fontWeight(.bold)
//                            .font(.callout)
//                            .foregroundStyle(ThemeColors.shared(for: colorScheme).secondaryText)
//                    }
//                    BetaBadge()
//                }
//            }

            ToolbarItem { Spacer() }

            TahoeToolbarItem(isGroup: true) {

                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                        consoleManager.showConsole.toggle()
                    }
                } label: {
                    Label("Console", systemImage: consoleManager.showConsole ? "terminal.fill" : "terminal")
                }
                .help("Toggle console output")

                Button {
                    selectAllApps()
                    updateSelectedApps()
                } label: {
                    if updateManager.isUpdatingAll {
                        // Show circular progress with count during batch update
                        CircularProgressView(
                            progress: updateManager.updateAllProgress,
                            size: 20,
                            lineWidth: 3,
                            badgeText: "\(updateManager.completedAppsCount)/\(updateManager.totalAppsToUpdate)"
                        )
                    } else {
                        Label("Update All", systemImage: "arrow.down.circle")
                            .badge(updateManager.totalUpdateCount)
                    }
                }
                .help(updateManager.isUpdatingAll ? "Updating apps..." : "Update all available apps")
                .disabled(allUpdateableApps.isEmpty || !updateManager.scanningSources.isEmpty || updateManager.isUpdatingAll)

                if updateManager.isScanning {
                    // Show stop button during scan
                    Button {
                        updateManager.cancelScan()
                    } label: {
                        Label("Stop", systemImage: "stop.circle")
                    }
                    .help("Stop checking for updates")
                } else {
                    Button("Check Selected…") {
                        checkPaths = selectedApp.map { [$0.appInfo.path] } ?? []
                        choosingApps = true
                    }
                    .disabled(updateManager.isUpdatingAll)
                    Button("Check All") {
                        startCheck()
                    }
                    .help("Check installed apps using the enabled sources")
                    .disabled(updateManager.isUpdatingAll)
                }

                Button {
                    hiddenSidebar.toggle()
                } label: {
                    Label("Hidden", systemImage: "sidebar.trailing")
                }
                .help("Show hidden updates")


            }
        }
        .sheet(isPresented: $choosingApps) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Check selected apps").font(.headline)
                Text("App Store checks send app identifiers to Apple. Sparkle checks contact the selected apps’ update feeds.")
                    .font(.callout)
                List(appState.sortedApps.filter {
                    !$0.webApp && ((sources.appStore.enabled && $0.isAppStore) || (sources.sparkle.enabled && $0.hasSparkle))
                }, id: \.path) { app in
                    Toggle(app.appName, isOn: Binding(
                        get: { checkPaths.contains(app.path) },
                        set: { selected in
                            if selected { checkPaths.insert(app.path) } else { checkPaths.remove(app.path) }
                        }
                    ))
                    .toggleStyle(.checkbox)
                    .help(app.path.path)
                }
                HStack {
                    Spacer()
                    Button("Cancel") { choosingApps = false }.keyboardShortcut(.cancelAction)
                    Button("Check Selected") {
                        choosingApps = false
                        startCheck(paths: checkPaths)
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(checkPaths.isEmpty || updateManager.isScanning)
                }
            }
            .padding()
            .frame(width: 440, height: 420)
        }
        .onDisappear {
            UpdaterDebugLogger.shared.clearLogs()
        }
    }

    private func startCheck(paths: Set<URL>? = nil) {
        guard !updateManager.isScanning, !updateManager.isUpdatingAll else { return }
        updateManager.currentScanTask = Task {
            await updateManager.scanForUpdates(forceReload: paths == nil, selectedPaths: paths)
        }
    }

    private func selectAllApps() {
        // Select all apps across all sources (skip unsupported - they can't be updated)
        for (source, apps) in updateManager.updatesBySource {
            guard source != .unsupported && source != .current else { continue }
            var updatedApps = apps
            for index in updatedApps.indices {
                updatedApps[index].isSelectedForUpdate = true
            }
            updateManager.updatesBySource[source] = updatedApps
        }
    }

//    private func deselectAllApps() {
//        // Deselect all apps across all sources (skip unsupported - they can't be updated)
//        for (source, apps) in updateManager.updatesBySource {
//            guard source != .unsupported else { continue }
//            var updatedApps = apps
//            for index in updatedApps.indices {
//                updatedApps[index].isSelectedForUpdate = false
//            }
//            updateManager.updatesBySource[source] = updatedApps
//        }
//    }

    private func updateSelectedApps() {
        GlobalConsoleManager.shared.appendOutput("Starting update of \(selectedAppsCount) selected app(s)...\n", source: CurrentPage.updater.title)
        Task {
            await updateManager.updateSelectedApps()
            GlobalConsoleManager.shared.appendOutput("✓ Completed update operation\n", source: CurrentPage.updater.title)
        }
    }
}

