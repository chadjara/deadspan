import SwiftUI

struct SettingsView: View {
    @Environment(Game.self) private var game
    @State private var name = ""
    @State private var asksToStartAgain = false
    @FocusState private var isTyping: Bool

    var body: some View {
        @Bindable var game = game
        Page(title: "Settings", back: leave) {
            VStack(spacing: 14) {
                group("Player") {
                    HStack(spacing: 10) {
                        Text("Name").font(.plain(19)).foregroundStyle(Theme.ink)
                        TextField("Your name", text: $name)
                            .font(.heavy(20, .headline)).foregroundStyle(Theme.ink).multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.words).autocorrectionDisabled().submitLabel(.done).focused($isTyping)
                            .onSubmit { game.rename(name) }.accessibilityIdentifier("name")
                    }
                    .frame(minHeight: 44)
                }
                group("Look") {
                    choice("Appearance", $game.settings.appearance, Settings.Appearance.allCases) { $0.name }
                    note("Dark mode also turns day into night on the bridge.")
                }
                group("Sound and touch") {
                    toggle("Sound effects", $game.settings.sound)
                    toggle("Music", $game.settings.music)
                    toggle("Vibration", $game.settings.vibration)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Drag speed").font(.plain(19)).foregroundStyle(Theme.ink)
                        HStack(spacing: 12) {
                            Image(systemName: "tortoise.fill").foregroundStyle(Theme.quiet)
                            Slider(value: $game.settings.dragSpeed, in: 0.6...1.6, step: 0.1).accessibilityLabel(Text("Drag speed"))
                            Image(systemName: "hare.fill").foregroundStyle(Theme.quiet)
                        }
                        .frame(minHeight: 40)
                    }
                }
                group("Picture") {
                    choice("Frame rate", $game.settings.frameRate, Settings.FrameRate.allCases) { $0.name }
                    note("Smoothest runs at up to 120 frames a second on phones that can show it.")
                    toggle("Show frame rate", $game.settings.showsFrameRate)
                    toggle("Less motion", $game.settings.lessMotion)
                }
                group("Progress") {
                    note("Your name, settings and progress are saved only on this device. The game has no accounts and sends nothing to a server.")
                    Button(role: .destructive) { asksToStartAgain = true } label: { Text("Start the campaign again").foregroundStyle(Theme.bad) }
                        .buttonStyle(PlateButtonStyle(color: Theme.inset))
                }
                Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")").font(.plain(15, .footnote)).foregroundStyle(Theme.quiet)
            }
        }
        .onAppear { name = game.save.name }
        .onChange(of: isTyping) { _, typing in if !typing { game.rename(name); name = game.save.name } }
        .confirmationDialog("Start again from level 1?", isPresented: $asksToStartAgain, titleVisibility: .visible) {
            Button("Erase my progress", role: .destructive) { game.startAgain() }
            Button("Keep playing", role: .cancel) {}
        } message: {
            Text("This erases your levels, guns, upgrades and scrap. It cannot be undone.")
        }
    }

    private func leave() {
        game.rename(name)
        game.go(.menu)
    }

    private func group(_ title: LocalizedStringKey, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.heavy(22, .title3)).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .plate()
    }

    private func toggle(_ name: LocalizedStringKey, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: value) { Text(name).font(.plain(19)).foregroundStyle(Theme.ink) }.frame(minHeight: 40)
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.plain(16, .subheadline)).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
    }

    private func choice<Option: Hashable & Identifiable>(_ title: LocalizedStringKey, _ value: Binding<Option>, _ options: [Option], name: @escaping (Option) -> LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.plain(19)).foregroundStyle(Theme.ink)
            HStack(spacing: 6) {
                ForEach(options) { option in
                    let isChosen = value.wrappedValue == option
                    Button { value.wrappedValue = option } label: {
                        Text(name(option)).font(.heavy(18, .headline)).foregroundStyle(isChosen ? Theme.onAccent : Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, minHeight: 44).background(isChosen ? Theme.accent : Theme.inset, in: SignShape(cut: 9)).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(isChosen ? .isSelected : [])
                }
            }
            .accessibilityElement(children: .contain).accessibilityLabel(Text(title))
        }
    }
}
