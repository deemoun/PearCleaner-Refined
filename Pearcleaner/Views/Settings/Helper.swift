//
//  Helper.swift
//  Pearcleaner
//
//  Created by Alin Lupascu on 3/14/25.
//

// Modified for the independent Refined fork.
import SwiftUI
import Foundation
import AlinFoundation

struct HelperSettingsTab: View {
    @Environment(\.colorScheme) var colorScheme
    @ObservedObject private var helperToolManager = HelperToolManager.shared
    @State private var commandOutput: String = "Command output will display here"
    @State private var commandToRun: String = "whoami"
    @State private var commandToRunManual: String = ""
    @State private var showTestingUI: Bool = false

    var body: some View {
        VStack(spacing: 20) {

            // === Frequency ============================================================================================
            PearGroupBox(
                header: {
                    HStack {
                        Text("Management").foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText).font(.title2)
                        Spacer()
//                        Button(action: {
                    }

                },
                content: {

                    VStack {
                        HStack(spacing: 0) {
                            Image(systemName: "key")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 20, height: 20)
                                .padding(.trailing)
                                .foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText)
                                .onTapGesture {
                                    showTestingUI.toggle()
                                }
                            Text("Enable the privileged helper")
                                .font(.callout)
                                .foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText)
                                .frame(minWidth: 450, maxWidth: .infinity, alignment: .leading)

//                            Spacer()

                            Toggle(isOn: Binding(
                                get: { helperToolManager.isHelperToolInstalled },
                                set: { newValue in
                                    Task {
                                        if newValue {
                                            await helperToolManager.manageHelperTool(action: .install)
                                        } else {
                                            await helperToolManager.manageHelperTool(action: .uninstall)
                                        }
                                    }
                                }
                            ), label: {
                            })
                            .disabled(!helperToolManager.supportsPrivilegedHelper)
                            .toggleStyle(SettingsToggle())
                            .frame(alignment: .trailing)

                        }

                        Divider()
                            .padding(.vertical, 5)

                        HStack {
                            Text(helperToolManager.message)
                                .font(.footnote)
                                .foregroundStyle(ThemeColors.shared(for: colorScheme).secondaryText)
                            Spacer()

                        }
                    }
                    .padding(5)



                })


            PearGroupBox(header: {
                Text("Information").foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText).font(.title2)
            }, content: {
                VStack(alignment: .leading, spacing: 12) {
                    Text("The helper is a local macOS background service that runs commands as the administrator (root) on PearCleaner Refined’s behalf. For example, it can move protected files to the Trash, remove package receipts, and manage system services.")
                    Text("Enable it when you need those operations. macOS may ask you to approve the background service in System Settings. Once approved, it can work without a password prompt for each action. You can turn it off here.")
                    Text("The helper checks PearCleaner Refined’s signing identity. Using it requires a signed build. You can browse apps and check for updates with the helper turned off.")
                }
                .font(.body)
                .foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText)

            })

            PearGroupBox(header: {
                Text("Helper Playground").foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText).font(.title2)
            }, content: {
                VStack {

                    Picker("Example privileged commands", selection: $commandToRun) {
                        Text(verbatim: "whoami").tag("whoami")
                        Text(verbatim: "systemsetup -getsleep").tag("systemsetup -getsleep")
                        Text(verbatim: "systemsetup -getcomputername").tag("systemsetup -getcomputername")
                    }
                    .foregroundStyle(ThemeColors.shared(for: colorScheme).primaryText)
                    .pickerStyle(MenuPickerStyle())
                    .onChange(of: commandToRun) { _, newValue in
                        if helperToolManager.isHelperToolInstalled {
                            Task {
                                let (success, output) = await helperToolManager.runCommand(commandToRun)
                                if success {
                                    commandOutput = output
                                } else {
                                    commandOutput = "Error: \(output)"
                                }
                            }
                        }
                    }
                    .onAppear{
                        if helperToolManager.isHelperToolInstalled {
                            Task {
                                let (success, output) = await helperToolManager.runCommand(commandToRun)
                                if success {
                                    commandOutput = output
                                } else {
                                    commandOutput = "Error: \(output)"
                                }
                            }
                        }
                    }

                    TextField("Enter manual command here, Enter to run", text: $commandToRunManual)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 8).strokeBorder(ThemeColors.shared(for: colorScheme).secondaryText.opacity(0.2), lineWidth: 1))
                        .textFieldStyle(.plain)
                        .onSubmit {
                            Task {
                                let (success, output) = await helperToolManager.runCommand(commandToRunManual)
                                if success {
                                    commandOutput = output
                                } else {
                                    commandOutput = "Error: \(output)"
                                }
                            }
                        }

                    ScrollView {
                        Text(commandOutput)
                            .font(.system(.body, design: .monospaced))
                            .foregroundStyle(ThemeColors.shared(for: colorScheme).secondaryText)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                            .padding()
                    }
                    .frame(height: 150)
                    .frame(maxWidth: .infinity)
                    .background(.tertiary.opacity(0.1))
                    .cornerRadius(8)

                    Text("**whoami** command should return 'root' if helper is running correctly.").font(.footnote).foregroundStyle(ThemeColors.shared(for: colorScheme).secondaryText)
                        .padding(.top, 5)
                }
                .padding(5)
            })
            .disabled(!helperToolManager.isHelperToolInstalled)
            .opacity(helperToolManager.isHelperToolInstalled ? 1 : 0.5)


        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task {
                await helperToolManager.manageHelperTool()
            }
            if helperToolManager.isHelperToolInstalled && showTestingUI {
                Task {
                    let (success, output) = await helperToolManager.runCommand(commandToRun)
                    if success {
                        commandOutput = output
                    } else {
                        printOS("Helper: \(output)")
                    }
                }
            }
        }

    }

}
