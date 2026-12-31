import SwiftUI
import TopsoilKit

struct ProtectedPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        PageLayout(about: model.advanced ? "What Mole must leave alone. Mole's built-in safety rules always apply on top of these lists. Installers do not follow them." : "Files and folders you add here are never cleaned. Only installers you pick yourself still go.") {
            if model.advanced {
                Button("Edit Clean List…") { model.open("Protected from Clean", ["clean", "--whitelist"]) }
                Button("Edit Tune-up List…") { model.open("Skipped by Tune-up", ["optimize", "--whitelist"]) }
            }
        } options: {} content: {
            HStack(spacing: 0) {
                PathListView(title: "Never cleaned", file: .clean, empty: model.advanced ? "Mole's defaults are in use." : "Nothing added. Topsoil already leaves alone what it isn't sure about.") { model.job("clean").reset(); model.protectionChanged() }
                if model.advanced {
                    Color.line.frame(width: 1)
                    PathListView(title: "Skipped by Tune-up", file: .optimize, canAdd: false, empty: "Every task runs.") { model.job("optimize").reset() }
                }
            }
        }
        .id(model.advanced)
    }
}

struct SettingsPage: View {
    @Environment(AppModel.self) private var model
    @AppStorage("debug") private var debug = false
    @State private var touchID = "Checking…"
    @State private var removing = false

    var body: some View {
        PageLayout(about: model.advanced ? "Access, updates and Mole itself." : "What Topsoil may see, and how much it shows you.") {} options: {} content: {
        Form {
            Section("Advanced") {
                Toggle("Show advanced options", isOn: Binding(get: { model.advanced }, set: { model.advanced = $0 }))
                Text("Adds Mole's own terminal and texts, every single file in a scan, and options that take more but need you to know what they do.").foregroundStyle(Color.inkSoft)
            }
            if model.advanced { Section("Touch ID for admin access") {
                LabeledContent(touchID) {
                    if touchID != "On" { Button("Turn On…") { model.open("Turn on Touch ID", ["touchid", "enable"]) } }
                    if touchID != "Off" { Button("Turn Off…") { model.open("Turn off Touch ID", ["touchid", "disable"]) } }
                }
                Text("Lets you approve admin access in a terminal with your fingerprint. This changes a system setting for every terminal command, not only Mole.").foregroundStyle(Color.inkSoft)
            } }
            Section("Full Disk Access") {
                LabeledContent(model.access == .on ? "On" : model.access == .off ? "Off" : "Unknown") {
                    Button(model.access == .on ? "Change in System Settings" : "Open System Settings") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!) }
                }
                Text(model.access == .on
                    ? "Topsoil can look in protected folders and empty the Trash."
                    : "Lets Topsoil look in protected folders and empty the Trash. Turn on Topsoil in the list, then quit Topsoil and open it again.").foregroundStyle(Color.inkSoft)
            }
            if model.advanced { Section("Terminal") {
                LabeledContent("Tab completion for mo") {
                    Button("Preview") { model.open("Preview tab completion", ["completion", "--dry-run"]) }
                    Button("Set Up…") { model.open("Set up tab completion", ["completion"]) }
                }
                LabeledContent("Mole's own menu") { Button("Open") { model.open("Mole", []) } }
                Toggle("Show detailed logs when Mole runs", isOn: $debug)
            }
            Section("Version") {
                Text(model.version.isEmpty ? "Reading…" : model.version).font(.callout.monospaced()).textSelection(.enabled)
                LabeledContent("Updates") {
                    Button("Update") { model.open("Update Mole", ["update"]) }
                    Menu("More") {
                        Button("Reinstall Latest Version") { model.open("Reinstall Mole", ["update", "--force"]) }
                        Button("Install Unreleased Build") { model.open("Install unreleased Mole", ["update", "--nightly"]) }
                    }
                    .fixedSize()
                }
            }
            Section("Remove Mole") {
                LabeledContent("Uninstalls the mo command and its settings. Logs are kept.") {
                    Button("Preview") { model.open("Preview removing Mole", ["remove", "--dry-run"]) }
                    Button("Remove…", role: .destructive) { removing = true }
                        .confirmationDialog("Remove Mole from this Mac?", isPresented: $removing) {
                            Button("Remove Mole", role: .destructive) { model.open("Remove Mole", ["remove"]) }
                        } message: { Text("Topsoil cannot do anything without it. Your protected lists go to the Trash.") }
                }
            } }
        }
        .formStyle(.grouped).scrollContentBackground(.hidden)
        }
        .disabled(model.run?.running == true)
        .task(id: model.changes) {
            let text = (try? await Mole.run(["touchid", "status"]))?.text ?? ""
            touchID = text.localizedCaseInsensitiveContains("not configured") ? "Off" : text.localizedCaseInsensitiveContains("is enabled") ? "On" : "Unknown"
        }
    }
}
