import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var spotify: Spotify
    @State private var playlistActivity = Mode.focus.activities[0]
    @State private var playlistInput = ""
    @State private var invalidPlaylist = false

    init(model: AppModel) {
        self.model = model
        spotify = model.spotify
    }

    var body: some View {
        Form {
            Section("Session lengths") {
                ForEach(AppModel.Duration.allCases) { duration in
                    let value = Binding(get: { model.minutes(for: duration) },
                                        set: { model.setMinutes($0, for: duration) })
                    Stepper(value: value, in: 1...120) {
                        LabeledContent(duration.title, value: "\(value.wrappedValue) min")
                    }
                }
                Stepper(value: $model.longEvery, in: 2...8) {
                    LabeledContent("Long break after", value: "\(model.longEvery) focus sessions")
                }
            }
            Section {
                Button("Check for Updates…", action: model.checkForUpdates)
                Button("Show Welcome Tour", action: model.showWelcome)
            }
            Section("Behavior") {
                Toggle("Auto-start next Pomodoro phase", isOn: $model.autoStart)
                Toggle("Music follows timer", isOn: $model.musicFollowsTimer)
                Toggle("Show all multimedia", isOn: $spotify.showsAllMedia)
                Picker("Music player", selection: $spotify.musicPreference) {
                    ForEach(MusicPreference.musicApps, id: \.self) { preference in
                        Text(preference.rawValue).tag(preference)
                    }
                }
                .disabled(spotify.showsAllMedia)
                Picker("Tide lives on", selection: $model.home) {
                    ForEach(Home.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if model.home == .notch {
                    Picker("Notch shows on", selection: $model.notchScreens) {
                        ForEach(NotchScreens.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }
            }
            Section("Spotify playlists") {
                Picker("Activity", selection: $playlistActivity) {
                    ForEach(Mode.allCases, id: \.self) { mode in
                        Section(mode.title) {
                            ForEach(mode.activities) { activity in
                                Text(activity.title).tag(activity)
                            }
                        }
                    }
                }
                TextField("Playlist", text: $playlistInput, prompt: Text("Paste a Spotify playlist link or URI"))
                    .onSubmit(save)
                HStack {
                    if invalidPlaylist {
                        Text("Enter a Spotify playlist link or URI.")
                            .font(.caption)
                            .foregroundStyle(.red)
                    } else {
                        Text(model.override(for: playlistActivity).isEmpty ? "Using default playlist" : "Using custom playlist")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Reset to Default") {
                        model.setPlaylist("", for: playlistActivity)
                        loadPlaylist()
                    }
                    .disabled(playlistInput.isEmpty && model.override(for: playlistActivity).isEmpty)
                    Button("Save", action: save)
                        .disabled(playlistInput == model.override(for: playlistActivity))
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 510, height: 600)
        .onAppear(perform: loadPlaylist)
        .onChange(of: playlistActivity) { loadPlaylist() }
        .onChange(of: playlistInput) { invalidPlaylist = false }
    }

    private func save() {
        invalidPlaylist = !model.setPlaylist(playlistInput, for: playlistActivity)
        if !invalidPlaylist { loadPlaylist() }
    }

    private func loadPlaylist() {
        playlistInput = model.override(for: playlistActivity)
        invalidPlaylist = false
    }
}
