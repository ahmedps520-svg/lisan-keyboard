import Foundation

enum Tone: String, CaseIterable, Identifiable, Codable {
    case natural, casual, friendly, formal, professional, playful, warm

    var id: String { rawValue }

    var title: String {
        switch self {
        case .natural: return "Natural"
        case .casual: return "Casual"
        case .friendly: return "Friendly"
        case .formal: return "Formal"
        case .professional: return "Professional"
        case .playful: return "Playful"
        case .warm: return "Warm"
        }
    }

    var symbol: String {
        switch self {
        case .natural: return "sparkles"
        case .casual: return "bubble.left.and.bubble.right"
        case .friendly: return "face.smiling"
        case .formal: return "building.columns"
        case .professional: return "briefcase"
        case .playful: return "party.popper"
        case .warm: return "heart"
        }
    }

    var subtitle: String {
        switch self {
        case .natural: return "Sounds like you, just in another language"
        case .casual: return "Relaxed, like texting a friend"
        case .friendly: return "Kind and upbeat"
        case .formal: return "Polite and respectful"
        case .professional: return "Clear, for work and clients"
        case .playful: return "Fun, with a light touch"
        case .warm: return "Caring, for family and close ones"
        }
    }
}

enum InsertMode: String, CaseIterable, Identifiable, Codable {
    /// The translation is written into the text field while you type, replacing itself as it improves.
    case live
    /// The translation waits in the bar above the keys until you tap it.
    case preview

    var id: String { rawValue }
    var title: String { self == .live ? "Live" : "Tap to insert" }
    var subtitle: String {
        self == .live
            ? "The translation appears in the message as you type."
            : "The translation waits above the keys until you tap it."
    }
}

enum EngineChoice: String, CaseIterable, Identifiable, Codable {
    /// AI translation online; Apple's on-device translation when offline or without Full Access.
    case smart
    case ai
    case onDevice

    var id: String { rawValue }
    var title: String {
        switch self {
        case .smart: return "Smart"
        case .ai: return "AI only"
        case .onDevice: return "On-device only"
        }
    }
    var subtitle: String {
        switch self {
        case .smart: return "AI translation with tone and slang. Switches to Apple's offline translation when there's no connection."
        case .ai: return "Always the AI translator. Needs internet and Full Access."
        case .onDevice: return "Apple's private translation on your iPhone. Works offline, no tones. iOS 26 or later."
        }
    }
}
