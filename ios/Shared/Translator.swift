import Foundation
#if canImport(Translation)
import Translation
#endif

enum LisanConfig {
    /// Address of the translation server (the Cloudflare Worker in /worker). Set at build time.
    static var proxyURL: URL? {
        guard let s = Bundle.main.object(forInfoDictionaryKey: "LisanProxyURL") as? String,
              !s.isEmpty, !s.hasPrefix("$("), let url = URL(string: s) else { return nil }
        return url
    }

    /// App key that keeps casual traffic off the server. Not a secret like an API key: the real AI key
    /// lives only on the server, and every translation also needs a purchase signed by Apple.
    static var clientKey: String {
        let s = (Bundle.main.object(forInfoDictionaryKey: "LisanClientKey") as? String) ?? ""
        return s.hasPrefix("$(") ? "" : s
    }

    static let terms = URL(string: "https://ahmedps520-svg.github.io/lisan-keyboard/terms.html")!
    static let privacy = URL(string: "https://ahmedps520-svg.github.io/lisan-keyboard/privacy.html")!
    static let support = URL(string: "mailto:contact@mamar.site")!
}

struct TranslationRequest: Hashable {
    var text: String
    var source: Language
    var target: Language
    var tone: Tone
}

enum TranslationError: LocalizedError, Equatable {
    /// Nothing can be translated until the user does something about it.
    case locked, needsFullAccess
    /// The AI allowance is used up: for today, or for the whole 3-Day Pass.
    case limit(daily: Bool)
    case offline, busy, tooLong, unsupported, failed

    var errorDescription: String? {
        switch self {
        case .locked: return "Translation is locked. Unlock it in the Lisan app."
        case .needsFullAccess: return "Translation needs Full Access"
        case .limit(daily: true): return "Today's AI allowance is used up. It resets at midnight."
        case .limit(daily: false): return "Your pass has used its AI allowance"
        case .offline: return "No connection"
        case .busy: return "The translator is busy. Try again in a moment."
        case .tooLong: return "That's too long to translate at once"
        case .unsupported: return "Apple can't translate this pair on your iPhone"
        case .failed: return "Couldn't translate that"
        }
    }

    var stopsTranslating: Bool { self == .locked || self == .needsFullAccess }
}

enum EngineUsed { case ai, onDevice }

struct TranslationResult: Equatable {
    let text: String
    let engine: EngineUsed
}

/// Picks the right translator for each request and remembers recent answers so retyping is instant.
final class TranslationService {
    static let shared = TranslationService()

    private final class Remembered {
        let result: TranslationResult
        init(_ result: TranslationResult) { self.result = result }
    }

    private let cache = NSCache<NSString, Remembered>()
    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 10
        c.waitsForConnectivity = false
        c.urlCache = nil
        return URLSession(configuration: c)
    }()

    /// - Parameter hasNetworkAccess: false inside the keyboard when Full Access is off.
    func translate(_ req: TranslationRequest, engine: EngineChoice, hasNetworkAccess: Bool) async throws -> TranslationResult {
        guard hasNetworkAccess else { throw TranslationError.needsFullAccess }
        guard let pass = await PassStore.shared.pass, !pass.isOver() else { throw TranslationError.locked }
        #if DEBUG
        if let sample = Samples.translation(of: req) { return sample }
        #endif
        let key = "\(req.source.code)|\(req.target.code)|\(req.tone.rawValue)|\(engine.rawValue)|\(req.text)" as NSString
        if let hit = cache.object(forKey: key) { return hit.result }
        let result = try await route(req, engine: engine, pass: pass)
        cache.setObject(Remembered(result), forKey: key)
        return result
    }

    private func route(_ req: TranslationRequest, engine: EngineChoice, pass: Pass) async throws -> TranslationResult {
        guard engine != .onDevice else { return TranslationResult(text: try await onDevice(req), engine: .onDevice) }
        do {
            // Once the allowance is gone there's no point asking the server until it resets.
            guard pass.used() < 1 else { throw TranslationError.limit(daily: pass.renews) }
            return TranslationResult(text: try await cloud(req, pass: pass), engine: .ai)
        } catch let error as TranslationError where engine == .smart && !error.stopsTranslating && error != .tooLong {
            // Fall back to Apple's translation, but report the real problem if that can't help either.
            guard let text = try? await onDevice(req) else { throw error }
            return TranslationResult(text: text, engine: .onDevice)
        }
    }

    // MARK: AI translation through the Lisan server

    private struct TranslateBody: Encodable {
        let pass: String
        let text: String
        let from: String
        let to: String
        let toHint: String?
        let tone: String
    }

    private struct PassBody: Encodable { let pass: String }

    private struct Reply: Decodable {
        struct PassStatus: Decodable {
            let endsAt: Double
            let used: Double
            let daily: Bool
        }
        let translation: String?
        let error: String?
        let pass: PassStatus?
    }

    private func cloud(_ req: TranslationRequest, pass: Pass) async throws -> String {
        let reply = try await post("translate", TranslateBody(
            pass: pass.signed, text: req.text, from: req.source.name, to: req.target.name,
            toHint: req.target.hint, tone: req.tone.rawValue), pass: pass)
        let text = (reply.translation ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw TranslationError.failed }
        return text
    }

    /// Asks the server how much of the pass is left, without using any of it.
    func check(_ pass: Pass) async {
        _ = try? await post("pass", PassBody(pass: pass.signed), pass: pass)
    }

    private func post(_ path: String, _ body: some Encodable, pass: Pass) async throws -> Reply {
        guard let base = LisanConfig.proxyURL else { throw TranslationError.failed }
        var r = URLRequest(url: base.appendingPathComponent(path))
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.setValue(LisanConfig.clientKey, forHTTPHeaderField: "X-Lisan-Key")
        r.httpBody = try JSONEncoder().encode(body)

        let data: Data
        do {
            data = try await session.data(for: r).0
        } catch let e as URLError where e.code == .cancelled {
            throw CancellationError()
        } catch {
            throw TranslationError.offline
        }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { throw TranslationError.failed }
        if let status = reply.pass {
            await PassStore.shared.report(for: pass.signed, endsAt: Date(timeIntervalSince1970: status.endsAt / 1000), used: status.used)
        }
        switch reply.error {
        case nil: return reply
        case "no_pass", "expired": throw TranslationError.locked
        case "daily_limit": throw TranslationError.limit(daily: true)
        case "pass_used": throw TranslationError.limit(daily: false)
        case "too_long": throw TranslationError.tooLong
        case "rate_limited", "busy", "testing_limit": throw TranslationError.busy
        default: throw TranslationError.failed
        }
    }

    // MARK: Apple's on-device translation

    private func onDevice(_ req: TranslationRequest) async throws -> String {
        guard let src = req.source.appleCode, let dst = req.target.appleCode, src != dst else {
            throw TranslationError.unsupported
        }
        #if canImport(Translation)
        if #available(iOS 26.0, *) {
            let session = TranslationSession(installedSource: Locale.Language(identifier: src),
                                             target: Locale.Language(identifier: dst))
            do {
                return try await session.translate(req.text).targetText
            } catch {
                throw TranslationError.unsupported
            }
        }
        #endif
        throw TranslationError.unsupported
    }
}

#if DEBUG
/// Stands in for the server and the App Store in automated screenshots. Not part of released builds.
enum Samples {
    private static let key = "useSamples"
    static var on: Bool { AppGroup.defaults.bool(forKey: key) }

    @MainActor static func start(pass: Pass?) {
        AppGroup.defaults.set(true, forKey: key)
        PassStore.shared.adopt(pass)
    }

    @MainActor static func stop() { AppGroup.defaults.set(false, forKey: key) }

    static let pass = Pass(signed: "sample", product: Plan.monthly.rawValue, endsAt: .now + 20 * 86_400, used: 0.35, checkedAt: .now)

    private static let known: [String: String] = [
        "Are we still on for tonight?": "لسا موعدنا الليلة؟",
        "I'll be ten minutes late, order without me": "بتأخر عشر دقايق، اطلبوا بدوني",
        "وصلت المطار": "I've landed",
    ]

    static func translation(of req: TranslationRequest) -> TranslationResult? {
        guard on else { return nil }
        let text = req.text.trimmingCharacters(in: .whitespaces)
        return TranslationResult(text: known[text] ?? "‹\(text)›", engine: .ai)
    }
}
#endif
