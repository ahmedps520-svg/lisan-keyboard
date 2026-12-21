import SwiftUI

struct EmojiPanel: View {
    @ObservedObject var model: KeyboardModel
    let material: KeyMaterial
    @AppStorage("recentEmoji") private var recent = ""
    @State private var visible: String?
    @Environment(\.verticalSizeClass) private var verticalSize

    private var isLow: Bool { verticalSize == .compact }
    private var rowHeight: CGFloat { isLow ? 35 : 38 }

    private var groups: [EmojiGroup] {
        let recents = recent.split(separator: " ").map(String.init)
        return (recents.isEmpty ? [] : [EmojiGroup(symbol: "clock", name: "Recent", emoji: recents)]) + EmojiGroup.all
    }

    var body: some View {
        VStack(spacing: 4) {
            ScrollViewReader { scroll in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(groups) { group in
                            LazyHGrid(rows: Array(repeating: GridItem(.fixed(rowHeight), spacing: 2), count: isLow ? 3 : 4), spacing: 2) {
                                ForEach(group.emoji, id: \.self) { emoji in
                                    Button { use(emoji) } label: {
                                        Text(emoji).font(.system(size: 29)).frame(width: 42, height: rowHeight)
                                    }
                                    .buttonStyle(Bounce())
                                }
                            }
                            .id(group.id)
                        }
                    }
                    .padding(.horizontal, 7)
                    .scrollTargetLayout()
                }
                .scrollPosition(id: $visible, anchor: .leading)
                .frame(height: isLow ? 112 : 162)

                HStack(spacing: 0) {
                    Button { model.click(); model.panel = .keys } label: {
                        Text(KeyLayouts.layerTitle(.letters, layout: model.layout))
                            .font(.system(size: 14, weight: .medium))
                            .frame(width: 54, height: 34)
                    }
                    .buttonStyle(CapStyle(colors: material.modifier, depth: 2.5))
                    .accessibilityLabel("Back to the keys")
                    ForEach(groups) { group in
                        Button {
                            model.click()
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { scroll.scrollTo(group.id, anchor: .leading) }
                        } label: {
                            Image(systemName: group.symbol)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle((visible ?? groups.first?.id) == group.id ? Color(material.accent.top) : .secondary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 38)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(group.name)
                    }
                    Button { model.click(); model.delete() } label: {
                        Image(systemName: model.layout == .arabic ? "delete.right" : "delete.left")
                            .font(.system(size: 17, weight: .medium))
                            .frame(width: 54, height: 34)
                    }
                    .buttonStyle(CapStyle(colors: material.modifier, depth: 2.5))
                    .buttonRepeatBehavior(.enabled)
                    .accessibilityLabel("Delete")
                }
                .padding(.horizontal, 7)
            }
        }
        .padding(.bottom, 6)
    }

    private func use(_ emoji: String) {
        model.click()
        model.type(emoji)
        let others = recent.split(separator: " ").map(String.init).filter { $0 != emoji }
        recent = ([emoji] + others).prefix(24).joined(separator: " ")
    }
}

private struct Bounce: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 1.25 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.5), value: configuration.isPressed)
    }
}

struct EmojiGroup: Identifiable {
    let symbol: String
    let name: String
    let emoji: [String]
    var id: String { symbol }

    private init(_ symbol: String, _ name: String, _ emoji: String) {
        self.init(symbol: symbol, name: name, emoji: emoji.split(separator: " ").map(String.init))
    }

    init(symbol: String, name: String, emoji: [String]) {
        self.symbol = symbol
        self.name = name
        self.emoji = emoji
    }

    static let all = [
        EmojiGroup("face.smiling", "Faces", "😀 😃 😄 😁 😆 😅 😂 🤣 🥲 😊 😇 🙂 🙃 😉 😌 😍 🥰 😘 😗 😙 😚 😋 😛 😜 🤪 😝 🤑 🤗 🤭 🫢 🤫 🤔 🫡 🤐 🤨 😐 😑 😶 🫠 😏 😒 🙄 😬 😮‍💨 😔 😪 🤤 😴 😷 🤒 🤕 🤢 🤮 🤧 🥵 🥶 🥴 😵 🤯 🥳 🥸 😎 🤓 🧐 😕 🫤 😟 🙁 😮 😯 😲 😳 🥺 🥹 😦 😧 😨 😰 😥 😢 😭 😱 😖 😣 😞 😓 😩 😫 🥱 😤 😡 😠 🤬 😈 💀 💩 🤡 👻 👽 🤖"),
        EmojiGroup("hand.thumbsup", "Hands and people", "👋 🤚 🖐️ ✋ 🖖 🫱 🫲 👌 🤌 🤏 ✌️ 🤞 🫰 🤟 🤙 👈 👉 👆 👇 ☝️ 👍 👎 ✊ 👊 🤛 🤜 👏 🙌 🫶 👐 🤲 🤝 🙏 ✍️ 💅 🤳 💪 👀 👂 🧠 🫀 👶 🧒 👦 👧 🧑 👨 👩 🧔 🧓 👴 👵 🧕 👳 🙋 🤷 🤦 🙇 💁 🙅 🙆 👨‍👩‍👧 👨‍👩‍👧‍👦 👫 👭 👬"),
        EmojiGroup("heart", "Hearts and signs", "❤️ 🧡 💛 💚 💙 💜 🖤 🤍 🤎 🩷 🩵 💔 ❤️‍🔥 ❣️ 💕 💞 💓 💗 💖 💘 💝 💯 💢 💥 💫 💦 💨 💬 💭 💤 ✅ ❌ ❓ ❗ ‼️ ⁉️ ⚠️ 🚫 ⭐ 🌟 ✨ ⚡ 🔥 🎉 🎊 🎈 🎁 🏆 🥇 🔔 🔕 🎵 🎶 ➕ ➖ ➡️ ⬅️ ⬆️ ⬇️ 🔴 🟢 🔵 ⚫ ⚪"),
        EmojiGroup("cup.and.saucer", "Food", "☕ 🍵 🫖 🥤 🧋 🧃 💧 🍽️ 🍞 🥐 🫓 🧇 🥞 🧀 🍳 🥚 🍔 🍟 🍕 🌭 🥪 🌮 🌯 🥙 🧆 🥗 🍝 🍜 🍲 🍛 🍣 🍱 🍚 🍗 🍖 🥩 🍤 🍿 🧂 🍎 🍌 🍇 🍓 🍒 🍑 🥭 🍍 🥝 🍉 🍊 🍋 🌴 🫒 🍅 🥑 🍆 🌽 🥕 🧄 🧅 🍰 🎂 🧁 🍩 🍪 🍫 🍬 🍦 🍯"),
        EmojiGroup("leaf", "Nature", "🌙 ☀️ 🌤️ ⛅ 🌧️ ⛈️ 🌩️ ❄️ 🌪️ 🌫️ 🌈 🌊 🌍 🏜️ 🌵 🌴 🌳 🌱 🌿 🍀 🌹 🌸 🌺 🌻 🌷 💐 🐪 🐫 🐎 🐴 🐐 🐑 🐄 🐓 🐱 🐈 🐶 🐕 🦊 🦁 🐯 🐻 🐼 🐨 🐸 🐵 🐔 🐧 🐦 🦅 🦉 🦋 🐝 🐞 🐢 🐍 🐙 🐠 🐬 🐳 🦈"),
        EmojiGroup("car", "Travel and places", "🚗 🚕 🚙 🚌 🏎️ 🚓 🚑 🚒 🛻 🚚 🚲 🛵 🏍️ ✈️ 🛫 🛬 🚀 🚁 🚆 🚇 🚢 ⛵ ⛽ 🚦 🗺️ 📍 🧳 🏠 🏡 🏢 🏥 🏦 🏨 🏪 🏫 🏭 🕌 🕋 🏟️ 🏖️ 🏝️ 🏕️ ⛰️ 🌇 🌆 🌃 🇸🇦 🇦🇪 🇰🇼 🇶🇦 🇧🇭 🇴🇲 🇪🇬 🇯🇴 🇱🇧 🇮🇶 🇲🇦 🇹🇷 🇵🇰 🇮🇳 🇵🇭 🇮🇩 🇧🇩 🇬🇧 🇺🇸 🇫🇷 🇩🇪 🇪🇸"),
        EmojiGroup("soccerball", "Things to do", "⚽ 🏀 🏈 🎾 🏐 🎱 🏓 🏸 🥊 🥋 ⛳ 🏊 🏃 🚴 🏋️ 🧘 🎮 🕹️ 🎲 ♟️ 🧩 🎯 🎳 🎨 🎬 🎤 🎧 🎸 🎹 🥁 📱 💻 ⌨️ 🖥️ 🖨️ 📷 🎥 📺 ⏰ ⏳ 🔋 💡 🔦 📚 📖 📝 ✏️ 📌 📎 ✂️ 📅 📈 📉 📊 📦 📫 💼 💰 💳 🧾 🔑 🔒 🔧 🔨 🧹 🧺 🛒 🛍️ 👕 👖 👗 👟 👓 🕶️ 💍 💄 🕯️ 🪔 📿"),
    ]
}
