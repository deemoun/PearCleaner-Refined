//
//  UpdateDetailView.swift
//  Pearcleaner
//
//  Created by Alin Lupascu on 11/19/25.
//

import SwiftUI
import AlinFoundation

struct UpdateDetailView: View {
    let appId: UUID
    @EnvironmentObject var updateManager: UpdateManager
    @EnvironmentObject var appState: AppState
    @Environment(\.colorScheme) var colorScheme
    @AppStorage("settings.interface.scrollIndicators") private var scrollIndicators: Bool = false
    @State private var showMASWarning = false

    // Look up live app data from updateManager - this makes the view reactive to status changes
    private var app: UpdateableApp? {
        updateManager.updatesBySource.values
            .flatMap { $0 }
            .first { $0.id == appId }
    }

    private var sourceColor: Color {
        guard let app = app else { return .gray }
        switch app.source {
        case .appStore:
            return .purple
        case .sparkle:
            return .orange
        case .unsupported:
            return .gray
        case .current:
            return .green
        }
    }

    private var isNonPrimaryRegion: Bool {
        guard let app = app, app.source == .appStore, let foundRegion = app.foundInRegion else {
            return false
        }
        let primaryRegion = Locale.autoupdatingCurrent.region?.identifier ?? "US"
        return foundRegion != primaryRegion
    }

    var body: some View {
        Group {
            if let app = app {
                contentView(for: app)
            } else {
                VStack {
                    Spacer()
                    Text("App not found")
                        .foregroundStyle(ThemeColors.shared(for: colorScheme).secondaryText)
                        .font(.title2)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .confirmationDialog(
            "App Store App Detected",
            isPresented: $showMASWarning,
            titleVisibility: .visible
        ) {
            if let app = app {
                Button("Update Anyway", role: .destructive) {
                    Task { await updateManager.updateApp(app) }
                }
                if let availableVersion = app.availableVersion {
                    let displayVersion = availableVersion
                    Button("Skip \(displayVersion)") {
                        updateManager.hideApp(app, skipVersion: app.availableVersion)
                    }
                } else {
                    Button("Skip This Version") {
                        updateManager.hideApp(app, skipVersion: app.availableVersion)
                    }
                }


                Button("Cancel", role: .cancel) { }
            }
        } message: {
            if let app = app {
                let sourceName = app.source == .sparkle ? "Sparkle" :
                                 "this source"
                Text("This app was installed from the App Store. Updating it via \(sourceName) will:\n• Break the App Store receipt and licensing\n• Remove the app from App Store tracking\n• Prevent future App Store updates\n\nProceed with caution.")
            }
        }
    }

    @ViewBuilder
    private func contentView(for app: UpdateableApp) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            // Header: App icon, name, version, action buttons
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 16) {
                    if let appIcon = app.appInfo.appIcon {
                        Image(nsImage: appIcon)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 80, height: 80)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text(app.appInfo.appName)
                                .font(.title)
                                .fontWeight(.bold)
                                .foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText)

                            // Pre-release indicator (Sparkle only)
                            if app.source == .sparkle && app.isPreRelease {
                                if #available(macOS 14.0, *) {
                                    Image(systemName: "flask.fill")
                                        .font(.title3)
                                        .foregroundStyle(.green)
                                        .help("Pre-release")
                                } else {
                                    Image(systemName: "testtube.2")
                                        .font(.title3)
                                        .foregroundStyle(.green)
                                        .help("Pre-release")
                                }
                            }

                            // App Store button (App Store only)
                            if app.source == .appStore, let appStoreURL = app.appStoreURL {
                                Button {
                                    openInAppStore(urlString: appStoreURL)
                                } label: {
                                    Image(systemName: ifOSBelow(macOS: 14) ? "cart.fill" : "storefront.fill")
                                        .font(.title3)
                                        .foregroundStyle(ThemeColors.shared(for: colorScheme).accent)
                                }
                                .buttonStyle(.plain)
                                .help("View in App Store")
                                .id(app.id)
                            }

                            // Unsupported indicator
                            if app.source == .unsupported {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.title3)
                                    .foregroundStyle(.orange)
                                    .help("Unsupported")
                            }

                            Spacer()

                            HStack(spacing: 8) {
                                // Status view (leading edge of button)
                                statusView(for: app)

                                // Action button (right edge)
                                buildExpandableActionButton(for: app)
                                    .id(app.id)
                            }

                        }

                        // Version info with build numbers
                        buildVersionText(for: app, colorScheme: colorScheme)
                            .font(.title3)
                            .help(buildNumberTooltip(for: app) ?? "")

                        // Non-primary region warning
                        if isNonPrimaryRegion, let region = app.foundInRegion {
                            Text("Found in \(region) App Store. Open in App Store to update.")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                }
            }

            Divider()

            if app.source == .unsupported {
                Text("This app has no supported update source.")
                    .id(app.id)
            }
            // Current apps: Show simple "up to date" message
            else if app.source == .current {
                VStack {
                    Spacer()
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 48))
                        .foregroundStyle(.green)
                    Text("App is up to date")
                        .font(.title2)
                        .foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText)
                        .padding(.top, 8)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id(app.id)
            }
            // All other apps: Show normal info and release notes
            else {
                // Release details (only for apps with updates)
                VStack(alignment: .leading, spacing: 16) {

                if let notes = app.fetchedReleaseNotes ?? app.releaseDescription, !notes.isEmpty {
                    ScrollView {
                        Text(verbatim: Self.notesText(notes))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                } else {
                    Text("No inline release notes").foregroundStyle(.secondary)
                }

                }
                .padding(.horizontal, 5)
                .id(app.id)

                // Metadata row at bottom
                Divider()

                metadataRow(for: app)
                    .id(app.id)
            }

            Spacer()
        }
        .padding(.horizontal, 15)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func metadataRow(for app: UpdateableApp) -> some View {
        HStack(spacing: 0) {
            // Released date
            HStack(spacing: 0) {
                Spacer()
                if let date = app.releaseDate {
                    Text(formatDate(date))
                        .font(.subheadline)
                        .foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText)
                } else {
                    Text("No Release Date")
                        .font(.subheadline)
                        .foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText)
                }
                Spacer()
            }

            // Source
            HStack(spacing: 0) {
                Spacer()
                HStack(spacing: 4) {
                    Text(app.source.rawValue)
                        .font(.subheadline)
                        .foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText)
                    if app.isIOSApp {
                        Text(verbatim: "(iOS)")
                            .font(.caption)
                            .foregroundStyle(ThemeColors.shared(for: colorScheme).secondaryText)
                    }
                }
                Spacer()
            }

            // Changelog
            HStack(spacing: 0) {
                Spacer()
                if let link = app.releaseNotesLink, let url = URL(string: link),
                   ["https", "http"].contains(url.scheme?.lowercased() ?? ""), let host = url.host {
                    ExternalNotesButton(url: url, host: host, loaded: app.fetchedReleaseNotes != nil) { content in
                        updateManager.updateFetchedReleaseNotes(for: app.id, content: content)
                    }
                    .id(app.id)
                }
                Spacer()
            }
            .id(app.id)
        }
        .padding(.vertical, 5)
    }

    @ViewBuilder
    private func statusView(for app: UpdateableApp) -> some View {
        switch app.status {
        case .checking, .downloading, .extracting, .installing, .verifying:
            HStack(spacing: 6) {
                Text(statusText(for: app.status))
                    .font(.caption)
                    .foregroundStyle(ThemeColors.shared(for: colorScheme).secondaryText)
                CircularProgressView(
                    progress: app.progress,
                    size: 20,
                    lineWidth: 5
                )
            }
        case .completed:
            Text(statusText(for: app.status))
                .font(.caption)
                .foregroundStyle(.green)
        case .failed:
            Text(statusText(for: app.status))
                .font(.caption)
                .foregroundStyle(.red)
        case .idle:
            EmptyView()
        }
    }

    @ViewBuilder
    private func actionButton(for app: UpdateableApp) -> some View {
        Button {
            if app.isIOSApp, let appStoreURL = app.appStoreURL {
                openInAppStore(urlString: appStoreURL)
            } else if isNonPrimaryRegion, let appStoreURL = app.appStoreURL {
                openInAppStore(urlString: appStoreURL)
            } else {
                Task { await updateManager.updateApp(app) }
            }
        } label: {
            Text(app.isIOSApp || isNonPrimaryRegion ? "Update in App Store" : "Update")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.green)
        .foregroundStyle(.white)
        .clipShape(Capsule())
        .disabled(app.status != .idle)
        .opacity(app.status == .idle ? 1.0 : 0.5)
    }

    private func buildExpandableActionButton(for app: UpdateableApp) -> ExpandableActionButton {
        // Current apps: Hide (primary) + Adopt (secondary, if applicable)
        if app.source == .current {
            let primaryAction = ActionButtonItem(
                title: "Hide \(app.appInfo.appName)",
                foregroundColor: .red,
                backgroundColor: ThemeColors.shared(for: colorScheme).secondaryBG,
                action: {
                    updateManager.hideApp(app, skipVersion: nil)
                }
            )

            let secondaryActions: [ActionButtonItem] = []

            return ExpandableActionButton(
                primaryAction: primaryAction,
                secondaryActions: secondaryActions
            )
        }
        // Unsupported apps: Hide only (no dropdown)
        else if app.source == .unsupported {
            let primaryAction = ActionButtonItem(
                title: "Hide",
                foregroundColor: .red,
                backgroundColor: ThemeColors.shared(for: colorScheme).primaryBG,
                action: {
                    updateManager.hideApp(app, skipVersion: nil)
                }
            )

            return ExpandableActionButton(
                primaryAction: primaryAction,
                secondaryActions: []
            )
        }
        // Apps with updates: Update (primary) + Skip + Hide + Adopt (secondary)
        else {
            let primaryAction = ActionButtonItem(
                title: app.isIOSApp || isNonPrimaryRegion ? "Update in App Store" : "Update",
                foregroundColor: .white,
                backgroundColor: .green,
                isDisabled: app.status != .idle,
                action: {
                    if app.isIOSApp, let appStoreURL = app.appStoreURL {
                        openInAppStore(urlString: appStoreURL)
                    } else if isNonPrimaryRegion, let appStoreURL = app.appStoreURL {
                        openInAppStore(urlString: appStoreURL)
                    } else if app.appInfo.isAppStore && app.source != .appStore {
                        // Warn for ANY non-App Store update (Sparkle)
                        showMASWarning = true
                    } else {
                        Task { await updateManager.updateApp(app) }
                    }
                }
            )

            var secondaryActions: [ActionButtonItem] = []

            // Skip button
            if let availableVersion = app.availableVersion {
                let displayVersion = availableVersion
                secondaryActions.append(ActionButtonItem(
                    title: "Skip \(displayVersion)",
                    foregroundColor: .orange,
                    backgroundColor: ThemeColors.shared(for: colorScheme).secondaryBG,
                    action: {
                        updateManager.hideApp(app, skipVersion: availableVersion)
                    }
                ))
            }

            // Hide button
            secondaryActions.append(ActionButtonItem(
                title: "Hide",
                foregroundColor: .red,
                backgroundColor: ThemeColors.shared(for: colorScheme).secondaryBG,
                action: {
                    updateManager.hideApp(app, skipVersion: nil)
                }
            ))

            return ExpandableActionButton(
                primaryAction: primaryAction,
                secondaryActions: secondaryActions
            )
        }
    }

    private func statusText(for status: UpdateStatus) -> String {
        switch status {
        case .idle:
            return ""
        case .checking:
            return "Checking..."
        case .downloading:
            return "Downloading..."
        case .extracting:
            return "Extracting..."
        case .installing:
            return "Installing..."
        case .verifying:
            return "Verifying installation..."
        case .completed:
            return "Completed"
        case .failed(let message):
            return "Failed: \(message)"
        }
    }

    private func buildVersionText(for app: UpdateableApp, colorScheme: ColorScheme) -> Text {
        // Current apps: Show only installed version (no arrow)
        if app.source == .current {
            if app.source == .sparkle, let installedBuild = app.appInfo.appBuildNumber {
                let displayBuild = installedBuild.count > 5 ? String(installedBuild.prefix(5)) + "..." : installedBuild
                return Text(verbatim: "\(app.appInfo.appVersion) (\(displayBuild))")
            }
            return Text(verbatim: app.appInfo.appVersion)
        }

        guard let availableVersion = app.availableVersion else {
            if app.source == .sparkle, let installedBuild = app.appInfo.appBuildNumber {
                let displayBuild = installedBuild.count > 5 ? String(installedBuild.prefix(5)) + "..." : installedBuild
                return Text(verbatim: "\(app.appInfo.appVersion) (\(displayBuild))")
            }
            return Text(verbatim: app.appInfo.appVersion)
        }

        let displayInstalledVersion = app.appInfo.appVersion
        let displayAvailableVersion = availableVersion

        // Full version display with build numbers for detail view
        if app.source == .sparkle {
            let installedBuild = app.appInfo.appBuildNumber
            let availableBuild = app.availableBuildNumber

            // Truncate build numbers to 6 characters
            let displayInstalledBuild = installedBuild.map { $0.count > 6 ? String($0.prefix(6)) + "..." : $0 }
            let displayAvailableBuild = availableBuild.map { $0.count > 6 ? String($0.prefix(6)) + "..." : $0 }

            if !displayInstalledVersion.isEmpty && !displayAvailableVersion.isEmpty &&
               displayInstalledVersion == displayAvailableVersion {
                var result = Text(verbatim: displayInstalledVersion).foregroundColor(.orange)
                if let build = displayInstalledBuild {
                    result = result + Text(verbatim: " (\(build))").foregroundColor(ThemeColors.shared(for: colorScheme).secondaryText)
                }
                result = result + Text(verbatim: " → ")
                result = result + Text(verbatim: displayAvailableVersion).foregroundColor(.green)
                result = result + Text(verbatim: " (")
                if let build = displayAvailableBuild {
                    result = result + Text(build).foregroundColor(ThemeColors.shared(for: colorScheme).secondaryText)
                }
                result = result + Text(verbatim: ")")
                return result
            } else if displayAvailableVersion.isEmpty, let availableBuild = displayAvailableBuild {
                var result = Text(verbatim: displayInstalledVersion).foregroundColor(.orange)
                if let build = displayInstalledBuild {
                    result = result + Text(verbatim: " (\(build))").foregroundColor(ThemeColors.shared(for: colorScheme).secondaryText)
                }
                result = result + Text(verbatim: " → build ")
                result = result + Text(availableBuild).foregroundColor(.green)
                return result
            } else {
                var result = Text(verbatim: displayInstalledVersion).foregroundColor(.orange)
                if let build = displayInstalledBuild {
                    result = result + Text(verbatim: " (\(build))").foregroundColor(ThemeColors.shared(for: colorScheme).secondaryText)
                }
                result = result + Text(verbatim: " → ")
                result = result + Text(verbatim: displayAvailableVersion).foregroundColor(.green)
                if let build = displayAvailableBuild {
                    result = result + Text(verbatim: " (\(build))").foregroundColor(ThemeColors.shared(for: colorScheme).secondaryText)
                }
                return result
            }
        } else {
            var result = Text(verbatim: displayInstalledVersion).foregroundColor(.orange)
            result = result + Text(verbatim: " → ")
            result = result + Text(verbatim: displayAvailableVersion).foregroundColor(.green)
            return result
        }
    }

    private func buildNumberTooltip(for app: UpdateableApp) -> String? {
        let installedBuild = app.appInfo.appBuildNumber
        let availableBuild = app.availableBuildNumber

        // Only show tooltip if at least one build number exists and is > 6 chars
        guard (installedBuild?.count ?? 0) > 6 || (availableBuild?.count ?? 0) > 6 else {
            return nil
        }

        if app.source == .current {
            if let build = installedBuild {
                return "Build: \(build)"
            }
        } else {
            // Apps with updates
            var parts: [String] = []
            if let installed = installedBuild {
                parts.append("Installed: \(installed)")
            }
            if let available = availableBuild {
                parts.append("Available: \(available)")
            }
            return parts.joined(separator: " → ")
        }

        return nil
    }

    private func formatDate(_ dateString: String) -> String {
        // RFC 2822 format (e.g., "Mon, 17 Nov 2025 18:53:41 -0800")
        let rfc2822Formatter = DateFormatter()
        rfc2822Formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        rfc2822Formatter.locale = Locale(identifier: "en_US_POSIX")

        if let date = rfc2822Formatter.date(from: dateString) {
            let displayFormatter = DateFormatter()
            displayFormatter.dateStyle = .medium
            displayFormatter.timeStyle = .none
            return displayFormatter.string(from: date)
        }

        // Sparkle format (e.g., "17 November 2025 18:53:41 +0000")
        let sparkleFormatter = DateFormatter()
        sparkleFormatter.dateFormat = "dd MMMM yyyy HH:mm:ss Z"
        sparkleFormatter.locale = Locale(identifier: "en_US_POSIX")

        if let date = sparkleFormatter.date(from: dateString) {
            let displayFormatter = DateFormatter()
            displayFormatter.dateStyle = .medium
            displayFormatter.timeStyle = .none
            return displayFormatter.string(from: date)
        }

        // Common datetime format (e.g., "2021-11-18 17:06:23")
        let datetimeFormatter = DateFormatter()
        datetimeFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        datetimeFormatter.locale = Locale(identifier: "en_US_POSIX")

        if let date = datetimeFormatter.date(from: dateString) {
            let displayFormatter = DateFormatter()
            displayFormatter.dateStyle = .medium
            displayFormatter.timeStyle = .none
            return displayFormatter.string(from: date)
        }

        // Date-only format (e.g., "2021-11-18")
        let dateOnlyFormatter = DateFormatter()
        dateOnlyFormatter.dateFormat = "yyyy-MM-dd"
        dateOnlyFormatter.locale = Locale(identifier: "en_US_POSIX")

        if let date = dateOnlyFormatter.date(from: dateString) {
            let displayFormatter = DateFormatter()
            displayFormatter.dateStyle = .medium
            displayFormatter.timeStyle = .none
            return displayFormatter.string(from: date)
        }

        // ISO 8601 format without separators (e.g., "2025-11-03T04:59:29Z")
        let compactISO8601Formatter = DateFormatter()
        compactISO8601Formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss'Z'"
        compactISO8601Formatter.locale = Locale(identifier: "en_US_POSIX")
        compactISO8601Formatter.timeZone = TimeZone(secondsFromGMT: 0)

        if let date = compactISO8601Formatter.date(from: dateString) {
            let displayFormatter = DateFormatter()
            displayFormatter.dateStyle = .medium
            displayFormatter.timeStyle = .none
            return displayFormatter.string(from: date)
        }

        // ISO 8601 format (flexible catch-all)
        let iso8601Formatter = ISO8601DateFormatter()
        iso8601Formatter.formatOptions = [.withInternetDateTime, .withDashSeparatorInDate, .withColonSeparatorInTime, .withFractionalSeconds]
        if let date = iso8601Formatter.date(from: dateString) {
            let displayFormatter = DateFormatter()
            displayFormatter.dateStyle = .medium
            displayFormatter.timeStyle = .none
            return displayFormatter.string(from: date)
        }

        // If all parsing fails, return original string
        return dateString
    }

    private func openInAppStore(urlString: String) {
        guard var urlComponents = URLComponents(string: urlString) else {
            return
        }
        urlComponents.scheme = "macappstore"
        if let url = urlComponents.url {
            NSWorkspace.shared.open(url)
        }
    }

    // Parse markup as text. Rendering HTML in a web view can load remote images or styles.
    static func notesText(_ notes: String) -> String {
        guard notes.range(of: "<[a-zA-Z][^>]*>", options: .regularExpression) != nil else { return notes }
        let spaced = notes.replacingOccurrences(of: "(?i)<br\\s*/?>|</(?:p|div|li|h[1-6])>", with: "$0\n", options: .regularExpression)
        guard let document = try? XMLDocument(xmlString: spaced, options: [.documentTidyHTML, .nodeLoadExternalEntitiesNever]) else { return notes }
        return document.rootElement()?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? notes
    }
}

private struct ExternalNotesButton: View {
    let url: URL
    let host: String
    let loaded: Bool
    let onLoad: (String) -> Void
    @State private var loading = false
    @State private var failed = false

    var body: some View {
        VStack {
            Button(loaded ? "Release notes loaded" : "Load release notes from \(host)") {
                loading = true
                failed = false
                Task {
                    defer { loading = false }
                    do {
                        let session = URLSession(configuration: .ephemeral)
                        defer { session.finishTasksAndInvalidate() }
                        let (data, response) = try await session.data(for: URLRequest(url: url, timeoutInterval: 15))
                        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                              let text = String(data: data, encoding: .utf8), !text.isEmpty else {
                            throw URLError(.cannotDecodeContentData)
                        }
                        onLoad(text)
                    } catch { failed = true }
                }
            }
            .disabled(loaded || loading)
            if failed { Text("Couldn’t load the release notes. Try again.").font(.caption) }
        }
    }
}
