import AppKit
import QQMenuPlayer
import SwiftUI

struct SettingsView: View {
    @Bindable var preferences: PlayerPreferences
    @Bindable var launchAtLogin: LaunchAtLoginController

    var body: some View {
        Form {
            Section("通用") {
                Toggle(
                    "开机时自动启动",
                    isOn: Binding(
                        get: { launchAtLogin.isEnabled },
                        set: { launchAtLogin.setEnabled($0) }
                    )
                )

                if launchAtLogin.requiresApproval {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.circle")
                            .foregroundStyle(.orange)
                        Text("需要在系统设置的“登录项”中允许")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("打开系统设置") {
                            launchAtLogin.openSystemSettings()
                        }
                        .controlSize(.small)
                    }
                }

                if let errorMessage = launchAtLogin.errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("菜单栏") {
                Toggle("显示同步歌词", isOn: $preferences.showsMenuBarLyrics)
                Toggle(
                    "暂停 15 秒后收成图标",
                    isOn: $preferences.collapsesAfterPause
                )
            }

            Section {
                LabeledContent("QQ Menu Player", value: "版本 0.1.0")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 430, height: 300)
        .onAppear {
            launchAtLogin.refresh()
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: NSApplication.didBecomeActiveNotification
            )
        ) { _ in
            launchAtLogin.refresh()
        }
    }
}
