import SwiftUI

/// First launch: the keyboard types a message by itself while the translation grows above it.
struct WelcomeView: View {
    @EnvironmentObject private var settings: LisanSettings
    @State private var isSettingUp = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Lisan")
                .font(.system(.title2, weight: .heavy).width(.expanded))
                .frame(height: 48)
            Spacer(minLength: 12)
            SelfTypingKeyboard()
            Spacer(minLength: 20)
            Text("Type in your language.\nSend in theirs.")
                .font(.system(.largeTitle, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
            Text("A keyboard that translates as you type, in WhatsApp, Messages and every other app.")
                .foregroundStyle(Paint.faint)
                .padding(.top, 8)
            WideKey(title: "Set up the keyboard") { isSettingUp = true }
                .padding(.top, 24)
            Button("Look around first") { settings.onboarded = true }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Paint.faint)
                .frame(maxWidth: .infinity, minHeight: 48)
        }
        .padding(.horizontal, 20)
        .background(Paint.body.ignoresSafeArea())
        .foregroundStyle(Paint.ink)
        .sheet(isPresented: $isSettingUp, onDismiss: { settings.onboarded = true }) { SetupView() }
    }
}

private struct SelfTypingKeyboard: View {
    private static let messages: [(typed: String, sent: String)] = [
        ("see you at eight", "أشوفك الساعة ثمانية"),
        ("bring the kids", "جيب العيال معك"),
        ("i miss your coffee", "وحشتني قهوتك"),
    ]
    @State private var typed = ""
    @State private var sent = ""
    @StateObject private var keys = DemoKeys()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 10) {
            Well {
                VStack(spacing: 8) {
                    Text(typed.isEmpty ? " " : typed)
                        .font(.title3)
                        .foregroundStyle(Paint.faint)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(sent.isEmpty ? " " : sent)
                        .font(.title.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .contentTransition(.opacity)
                }
                .padding(18)
            }
            DemoKeySurface(keys: keys)
                .frame(height: 200)
                .allowsHitTesting(false)
        }
        .padding(.horizontal, -8)
        .accessibilityElement()
        .accessibilityLabel("The keyboard types “see you at eight” and it becomes Arabic.")
        .task { await play() }
    }

    private func play() async {
        if reduceMotion {
            (typed, sent) = Self.messages[0]
            return
        }
        while !Task.isCancelled {
            for message in Self.messages {
                for character in message.typed {
                    keys.view?.demonstrate(character)
                    typed.append(character)
                    try? await Task.sleep(for: .milliseconds(character == " " ? 170 : 115))
                    if Task.isCancelled { return }
                }
                withAnimation(.easeOut(duration: 0.3)) { sent = message.sent }
                try? await Task.sleep(for: .seconds(2.4))
                if Task.isCancelled { return }
                withAnimation(.easeOut(duration: 0.2)) { (typed, sent) = ("", "") }
                try? await Task.sleep(for: .milliseconds(350))
            }
        }
    }
}

@MainActor private final class DemoKeys: ObservableObject { weak var view: KeySurfaceView? }

private struct DemoKeySurface: UIViewRepresentable {
    let keys: DemoKeys

    func makeUIView(context: Context) -> KeySurfaceView {
        let view = KeySurfaceView()
        view.apply(KeySurfaceState(badge: "EN"))
        keys.view = view
        return view
    }

    func updateUIView(_ view: KeySurfaceView, context: Context) {}
}

/// The three steps iOS asks for before a keyboard can be used.
struct SetupView: View {
    @EnvironmentObject private var settings: LisanSettings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var isOn = SystemSettings.keyboardIsOn
    @State private var hasFullAccess = LisanSettings.shared.keyboardHasFullAccess
    @State private var practice = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("Turn the keyboard on").font(.system(.title, weight: .bold))
                    step(1, "Open Settings, then Keyboards", "Switch Lisan on.", done: isOn)
                    step(2, "Allow Full Access", "The keyboard needs it to reach the translator. Your messages are translated and not stored.", done: isOn && hasFullAccess)
                    WideKey(title: "Open Settings", colors: isOn && hasFullAccess ? .plain : .signal) { SystemSettings.open() }
                    step(3, "Hold the globe key and choose Lisan", "Try it here:", done: isOn && settings.keyboardEverOpened)
                    Well {
                        TextField("Type something", text: $practice, axis: .vertical).padding(16).frame(minHeight: 54)
                            .accessibilityIdentifier("practice")
                    }
                    Link("What Full Access means and what Lisan sends", destination: LisanConfig.privacy)
                        .font(.subheadline.weight(.medium))
                }
                .padding(20)
            }
            .background(Paint.body.ignoresSafeArea())
            .foregroundStyle(Paint.ink)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .onChange(of: phase) { _, _ in look() }
        .onChange(of: practice) { _, _ in look() }
    }

    private func look() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
            isOn = SystemSettings.keyboardIsOn
            hasFullAccess = settings.keyboardHasFullAccess
        }
    }

    private func step(_ number: Int, _ title: String, _ detail: String, done: Bool) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Cap(colors: done ? .signal : .plain, down: done, radius: 9) {
                Group {
                    if done { Image(systemName: "checkmark") } else { Text("\(number)") }
                }
                .font(.system(size: 16, weight: .bold))
                .frame(width: 38, height: 36)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(Paint.faint)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? "Done" : "")
    }
}
