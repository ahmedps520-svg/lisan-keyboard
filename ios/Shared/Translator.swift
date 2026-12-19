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

    /// App key the server checks so that only Lisan can use it. Not a secret like an API key:
    /// the real AI key lives only on the server.
    static var clientKey: String {
        let s = (Bundle.main.object(forInfoDictionaryKey: "LisanClientKey") as? String) ?? ""
        return s.hasPrefix("$(") ? "" : s
    }
}

struct TranslationRequest: Hashable {
    var text: String
    var source: Language
    var target: Language
    var tone: Tone
}

enum TranslationError: LocalizedError {
    case notConfigured, offline, needsFullAccess, server(String), unsupported, emptyResult

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "AI translation isn't set up yet"
        case .offline: return "No connection"
        case .needsFullAccess: return "Turn on Full Access for AI translation"
        case .server(let m): return m
        case .unsupported: return "This language pair isn't available offline"
        case .emptyResult: return "No translation came back"
        }
    }
}

enum EngineUsed { case ai, onDevice }

/// Picks the right translator for each request and remembers recent answers so retyping is instant.
final class TranslationService {
    static let shared = TranslationService()

    private let cache = NSCache<NSString, NSString>()
    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 10
        c.waitsForConnectivity = false
        c.urlCache = nil
        return URLSession(configuration: c)
    }()

    /// - Parameter hasNetworkAccess: false inside the keyboard when Full Access is off.
    func translate(_ req: TranslationRequest, engine: EngineChoice, hasNetworkAccess: Bool) async throws -> (String, EngineUsed) {
        let text = req.text
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return ("", .ai) }
        let key = "\(req.source.code)|\(req.target.code)|\(req.tone.rawValue)|\(engine.rawValue)|\(text)" as NSString
        if let hit = cache.object(forKey: key) { return (hit as String, .ai) }

        let result = try await route(req, engine: engine, hasNetworkAccess: hasNetworkAccess)
        cache.setObject(result.0 as NSString, forKey: key)
        return result
    }

    private func route(_ req: TranslationRequest, engine: EngineChoice, hasNetworkAccess: Bool) async throws -> (String, EngineUsed) {
        switch engine {
        case .ai:
            guard hasNetworkAccess else { throw TranslationError.needsFullAccess }
            return (try await cloud(req), .ai)
        case .onDevice:
            return (try await onDevice(req), .onDevice)
        case .smart:
            guard hasNetworkAccess, LisanConfig.proxyURL != nil else {
                return (try await onDevice(req), .onDevice)
            }
            do {
                return (try await cloud(req), .ai)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                if let t = error as? TranslationError, case .server = t { throw t }
                // No connection: fall back to Apple's offline translation, but report the real problem if that fails too.
                do { return (try await onDevice(req), .onDevice) } catch { throw TranslationError.offline }
            }
        }
    }

    // MARK: AI translation through the Lisan server

    private struct Body: Encodable {
        let text: String
        let from: String
        let to: String
        let fromCode: String
        let toCode: String
        let toHint: String?
        let tone: String
    }

    private struct Reply: Decodable {
        let translation: String?
        let error: String?
    }

    private func cloud(_ req: TranslationRequest) async throws -> String {
        guard let base = LisanConfig.proxyURL else { throw TranslationError.notConfigured }
        var r = URLRequest(url: base.appendingPathComponent("translate"))
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !LisanConfig.clientKey.isEmpty { r.setValue(LisanConfig.clientKey, forHTTPHeaderField: "X-Lisan-Key") }
        r.httpBody = try JSONEncoder().encode(Body(
            text: req.text, from: req.source.name, to: req.target.name,
            fromCode: req.source.code, toCode: req.target.code, toHint: req.target.hint, tone: req.tone.rawValue))

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: r)
        } catch let e as URLError where e.code == .cancelled {
            throw CancellationError()
        } catch {
            throw TranslationError.offline
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let reply = try? JSONDecoder().decode(Reply.self, from: data)
        guard status == 200, let text = reply?.translation else {
            switch status {
            case 429: throw TranslationError.server("Too many translations, try again in a moment")
            case 401: throw TranslationError.server("Translation server rejected the app key")
            default: throw TranslationError.offline
            }
        }
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw TranslationError.emptyResult }
        return clean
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
            let response = try await session.translate(req.text)
            return response.targetText
        }
        #endif
        throw TranslationError.unsupported
    }
}
