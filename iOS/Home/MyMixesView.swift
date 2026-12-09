import Common
import SwiftUI

/// The My mixes tab: Saved, every named Mix with play, rename and delete, and History below it, the newest session
/// first. A tap on a Mix or a session plays it.
struct MyMixesView: View {
    let scenes: [SceneSummary]
    let library: MixLibrary
    let history: PlayHistory
    /// Plays a Scene or a Mix with a Purpose. A nil Purpose plays a Mix with its own.
    let play: (SceneSummary, MixLibrary.Mix?, Purpose?) -> Void
    @State private var renaming: MixLibrary.Mix?
    @State private var newName = ""
    @State private var deleting: MixLibrary.Mix?

    var body: some View {
        List {
            Section("Saved") {
                let mixes = library.mixes(among: scenes)
                if mixes.isEmpty {
                    Text("Save a Mix from the player's Save button.").foregroundStyle(.secondary)
                }
                ForEach(mixes) { mix in
                    savedRow(mix)
                }
            }
            Section("History") {
                if history.entries.isEmpty {
                    Text("The scenes you play show here.").foregroundStyle(.secondary)
                }
                ForEach(history.entries) { entry in
                    historyRow(entry)
                }
            }
        }
        .navigationTitle("My mixes")
        .alert("Rename Mix", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
                .accessibilityIdentifier("mixName")
            Button("Rename") {
                if let renaming { library.rename(renaming.id, to: newName) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog(
            "Delete \(deleting?.name ?? "")?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let deleting { library.delete(deleting.id) }
            }
            .accessibilityIdentifier("confirmDelete")
        }
    }

    private func savedRow(_ mix: MixLibrary.Mix) -> some View {
        let scene = scenes.first { $0.id == mix.sceneID }
        return Button {
            if let scene { play(scene, mix, nil) }
        } label: {
            LabeledContent {
                Image(systemName: "play.fill").foregroundStyle(.secondary)
            } label: {
                Text(mix.name)
                Text(scene?.title ?? "").foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("mix.\(mix.name)")
        .swipeActions {
            Button("Delete", role: .destructive) { deleting = mix }
            Button("Rename") {
                newName = mix.name
                renaming = mix
            }
        }
        .contextMenu {
            Button("Rename", systemImage: "pencil") {
                newName = mix.name
                renaming = mix
            }
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = mix }
        }
    }

    private func historyRow(_ entry: PlayHistory.Entry) -> some View {
        let scene = scenes.first { $0.id == entry.sceneID }
        let mix = library.mix(entry.mixID)
        let name = mix?.name ?? scene?.title ?? entry.sceneID
        let line = [name, entry.purpose.name, Self.when(entry.started), Self.length(entry.seconds)].joined(
            separator: ", ")
        return Button {
            if let scene { play(scene, mix, entry.purpose) }
        } label: {
            Text(line)
        }
        .accessibilityIdentifier("history.\(entry.sceneID)")
    }

    /// "Today 23:04", "Yesterday 23:04" or the date and time.
    static func when(_ date: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        if Calendar.current.isDateInToday(date) { return "today \(time)" }
        if Calendar.current.isDateInYesterday(date) { return "yesterday \(time)" }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    /// "45 min", or "under 1 min".
    static func length(_ seconds: Double) -> String {
        seconds < 60 ? "under 1 min" : "\(Int(seconds / 60)) min"
    }
}
