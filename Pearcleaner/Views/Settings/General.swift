//
//  General.swift
//  Pearcleaner
//
//  Created by Alin Lupascu on 11/5/23.
//

// Modified for the independent Refined fork.
import Foundation
import SwiftUI
import AlinFoundation
import UniformTypeIdentifiers

struct GeneralSettingsTab: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var locations: Locations
    @Environment(\.colorScheme) var colorScheme
    @AppStorage("settings.sentinel.enable") private var sentinel: Bool = false
    @AppStorage("settings.general.oneshot") private var oneShotMode: Bool = false
    @AppStorage("settings.general.cli") private var isCLISymlinked = false
    @AppStorage("settings.general.namesearchstrict") private var nameSearchStrict = false
    @AppStorage("settings.general.spotlight") private var spotlight = false
    @AppStorage("settings.general.searchSensitivity") private var sensitivityLevel: SearchSensitivityLevel = .strict
    @AppStorage("settings.general.deepLevelAlertShown") private var deepLevelAlertShown: Bool = false
    @AppStorage("settings.general.searchTextContent") private var searchTextContent: Bool = false
    @AppStorage("settings.updater.loadOnStartup") private var loadUpdatesOnStartup: Bool = false
    @State private var showDeepAlert: Bool = false

    var body: some View {
        VStack(spacing: 20) {

            // === Functionality ================================================================================================
            PearGroupBox(
                header: { Text("Functionality").foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText).font(.title2) },
                content: {
                    VStack {
                        HStack(spacing: 0) {
                            Image(systemName: oneShotMode ? "scope" : "circlebadge")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 15, height: 15)
                                .padding(.trailing)
                                .foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText)
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Close after uninstall")
                                    .font(.callout)
                                    .foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText)
                            }

                            InfoButton(text: String(localized: "When this mode is enabled, clicking the Uninstall button to remove an app will also close PearCleaner Refined right after.\nThis only affects PearCleaner Refined when it is opened via external means, like Sentinel Trash Monitor or a Deep Link.\nThis allows for single use of the app for a quick uninstall. When PearCleaner Refined is opened normally, this setting is ignored and will work as usual."))

                            Spacer()
                            Toggle(isOn: $oneShotMode, label: {
                            })
                            .toggleStyle(SettingsToggle())
                        }
                        .padding(5)



                        HStack(spacing: 0) {
                            Image(systemName: "arrow.down.circle")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 15, height: 15)
                                .padding(.trailing)
                                .foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText)
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Load app updates on startup")
                                    .font(.callout)
                                    .foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText)
                            }

                            InfoButton(text: String(localized: "Scan installed apps for updates at launch using the App Store and each app’s Sparkle feed. Some apps host their feeds on GitHub. PearCleaner Refined’s own checks are configured under Update Frequency."))

                            Spacer()
                            Toggle(isOn: $loadUpdatesOnStartup, label: {
                            })
                            .toggleStyle(SettingsToggle())
                        }
                        .padding(5)
                    }

                }
            )

            // === Search Sensitivity =====================================================================================================
            PearGroupBox(
                header: {
                    HStack(spacing: 0) {
                        Text("Search Sensitivity").foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText).font(.title2)
                        InfoButton(text: String(localized: """
                    The search sensitivity level controls how strict or lenient Refined is when finding related files for an app:

                    • Strict – \(SearchSensitivityLevel.strict.description)
                    
                    • Enhanced – \(SearchSensitivityLevel.enhanced.description)
                    
                    • Deep – \(SearchSensitivityLevel.deep.description)

                    At levels higher than Strict it is recommended to check found files manually.
                    """))
                        Spacer()

                        // Text content search toggle (Deep level only)
                        if sensitivityLevel == .deep {
                            HStack {

                                Spacer()

                                Button {
                                    searchTextContent.toggle()
                                } label: {
                                    Text("Search file content")
                                        .font(.callout)
                                        .foregroundStyle(ThemeColors.shared(for: colorScheme).secondaryText)
                                }
                                .buttonStyle(CircleCheckboxButtonStyle(isSelected: searchTextContent))
                                .padding(.horizontal, 5)

                            }

                        }

                        Text(verbatim: "\(sensitivityLevel.title)")
                            .font(.title3)
                            .fontWeight(.semibold)
                            .foregroundStyle(sensitivityLevel.color)
                            .padding(4)
                            .padding(.horizontal, 2)
                            .background {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(ThemeColors.shared(for: colorScheme).secondaryBG)
                            }
                    }
                },
                content: {
                    HStack {
                        Text("Fewer files").textCase(.uppercase).font(.caption2).foregroundStyle(ThemeColors.shared(for: colorScheme).secondaryText)
                        Slider(value: Binding(
                            get: { Double(sensitivityLevel.rawValue) },
                            set: { sensitivityLevel = SearchSensitivityLevel(rawValue: Int($0)) ?? .strict }
                        ), in: 0...Double(SearchSensitivityLevel.allCases.count - 1), step: 1)
                        .tint(sensitivityLevel.color)
                        .onChange(of: sensitivityLevel) { _, newLevel in
                            if newLevel == .deep && !deepLevelAlertShown {
                                showDeepAlert = true
                            }
                        }
                        Text("Most files").textCase(.uppercase).font(.caption2).foregroundStyle(ThemeColors.shared(for: colorScheme).secondaryText)
                    }
                    .padding(5)
                    .alert("Deep Search Level", isPresented: $showDeepAlert) {
                        Button("Okay") {
                            deepLevelAlertShown = true
                        }
                    } message: {
                        Text(SearchSensitivityLevel.deep.description)
                    }

                })

            // === Sentinel =====================================================================================================
            PearGroupBox(
                header: { Text("Sentinel Monitor").foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText).font(.title2) },
                content: {
                    HStack(spacing: 0) {
                        Image(systemName: sentinel ? "eye.circle" : "eye.slash.circle")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 15, height: 15)
                            .padding(.trailing)
                            .foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText)
                        Text("Detect when apps are moved to Trash")
                            .font(.callout)
                            .foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText)
                        InfoButton(text: String(localized: "When applications are moved to Trash, PearCleaner Refined will launch and find related files and folders for deletion."))
                        Spacer()

                        Toggle(isOn: $sentinel, label: {
                        })
                        .toggleStyle(SettingsToggle())
                        .onChange(of: sentinel) { _, newValue in
                            if newValue {
                                launchctl(load: true)
                            } else {
                                launchctl(load: false)
                            }
                        }

                    }
                    .padding(5)
                })

            // === CLI ==========================================================================================================
            PearGroupBox(
                header: { Text("Command Line").foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText).font(.title2) },
                content: {
                    VStack {
                        HStack(spacing: 0) {
                            Image(systemName: "terminal")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 15, height: 15)
                                .padding(.trailing)
                                .foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText)
                            VStack {

                                HStack {
                                    Text("PearCleaner Refined CLI support")
                                        .font(.callout)
                                        .foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText)
                                    InfoButton(text: String(localized: "Enabling the CLI will allow you to execute PearCleaner Refined actions from the Terminal. This will add refined command into /usr/local/bin so it's available directly from your PATH environment variable. Try it after enabling:\n\n> refined --help"))
                                    Spacer()
                                }


                                if !HelperToolManager.shared.isHelperToolInstalled {
                                    HStack {
                                        Text("Helper tool needs to be enabled")
                                            .foregroundStyle(Color.red)
                                            .font(.footnote)
                                        Spacer()
                                    }

                                }
                            }





                            Spacer()

                            Toggle(isOn: $isCLISymlinked, label: {
                            })
                            .toggleStyle(SettingsToggle())
                            .onChange(of: isCLISymlinked) { _, newValue in
                                if newValue {
                                    manageSymlink(install: true)
                                } else {
                                    manageSymlink(install: false)
                                }
                            }

                        }
                    }

                    .padding(5)
                })

        }
        .onAppear {
            Task {
                isCLISymlinked = checkCLISymlink()
            }
        }

    }


}



enum SearchSensitivityLevel: Int, CaseIterable, Identifiable {
    case strict, enhanced, deep

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .strict: return String(localized: "Strict")
        case .enhanced: return String(localized: "Enhanced")
        case .deep: return String(localized: "Deep")
        }
    }

    var color: Color {
        switch self {
        case .strict: return .orange
        case .enhanced: return .green
        case .deep: return .red
        }
    }

    var description: String {
        switch self {
        case .strict:
            return String(localized: "Exact string matches only for app name, bundle ID, and entitlements. Most conservative, recommended as default choice.")
        case .enhanced:
            return String(localized: "Everything in Strict plus partial string matches. May find a few unrelated files in some cases.")
        case .deep:
            return String(localized: "Everything in Enhanced plus adds company name and team identifier. Searches file contents, metadata, Finder comments, and files created by the app. Most comprehensive cleanup, finds all resources associated with the app and the developer, even other apps they create.")
        }
    }

}
