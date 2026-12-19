import SwiftUI

struct TryItView: View {
    @EnvironmentObject var settings: LisanSettings
    @State private var text = ""
    @State private var translation = ""
    @State private var busy = false
    @State private var error: String?
    @State private var task: Task<Void, Never>?
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    LanguagePairCard()
                    ToneStrip()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("You write in \(settings.input.name)")
                            .font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.55))
                        TextField("Type something you'd say to a friend…", text: $text, axis: .vertical)
                            .font(.system(size: 18, weight: .medium, design: .rounded))
                            .lineLimit(2...6)
                            .focused($focused)
                            .environment(\.layoutDirection, settings.input.rtl ? .rightToLeft : .leftToRight)
                            .padding(14)
                            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.08)))
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("They read in \(settings.output.name)")
                                .font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.55))
                            Spacer()
                            if busy { ProgressView().controlSize(.small) }
                        }
                        Text(translation.isEmpty ? (error ?? " ") : translation)
                            .font(.system(size: 20, weight: .semibold, design: .rounded))
                            .foregroundStyle(translation.isEmpty && error != nil ? Color.orange : .white)
                            .frame(maxWidth: .infinity, minHeight: 80, alignment: .topLeading)
                            .environment(\.layoutDirection, settings.output.rtl ? .rightToLeft : .leftToRight)
                            .textSelection(.enabled)
                            .padding(14)
                            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Brand.violet.opacity(0.18)))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Brand.gradient, lineWidth: 1).opacity(0.5))
                            .animation(.easeOut(duration: 0.2), value: translation)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Ideas to try").font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.55))
                        ForEach(samples, id: \.self) { s in
                            Button { text = s } label: {
                                Text(s).font(.system(size: 14, design: .rounded)).foregroundStyle(.white.opacity(0.85))
                                    .padding(.horizontal, 12).padding(.vertical, 8)
                                    .background(Capsule().fill(Color.white.opacity(0.07)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(18)
            }
        }
        .navigationTitle("Try it")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .onChange(of: text) { _, _ in run() }
        .onChange(of: settings.tone) { _, _ in run() }
        .onChange(of: settings.inputCode) { _, _ in run() }
        .onChange(of: settings.outputCode) { _, _ in run() }
        .onAppear { focused = true }
    }

    private var samples: [String] {
        switch settings.input.layout {
        case .arabic: return ["وش رايك نطلع نتعشى الليلة؟", "تأخرت شوي، بوصل بعد ربع ساعة", "مبروك! تستاهل كل خير"]
        case .cyrillic: return ["Привет! Как дела?", "Я опоздаю минут на десять"]
        default: return ["lol that's insane, no way 😂", "Running 10 min late, save me a seat", "Can we move the meeting to tomorrow?"]
        }
    }

    private func run() {
        task?.cancel()
        let req = TranslationRequest(text: text, source: settings.input, target: settings.output, tone: settings.tone)
        let engine = settings.engine
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            translation = ""; error = nil; busy = false
            return
        }
        busy = true
        task = Task {
            try? await Task.sleep(nanoseconds: 350_000_000)
            if Task.isCancelled { return }
            do {
                let (result, _) = try await TranslationService.shared.translate(req, engine: engine, hasNetworkAccess: true)
                if Task.isCancelled { return }
                await MainActor.run { translation = result; error = nil; busy = false }
            } catch is CancellationError {
            } catch {
                await MainActor.run {
                    translation = ""
                    self.error = (error as? LocalizedError)?.errorDescription ?? "Couldn't translate"
                    busy = false
                }
            }
        }
    }
}
