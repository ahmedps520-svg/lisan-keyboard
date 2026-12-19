import SwiftUI

struct ThemeCarousel: View {
    @EnvironmentObject var settings: LisanSettings

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(Themes.all) { theme in
                    let on = settings.themeID == theme.id
                    Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { settings.themeID = theme.id } } label: {
                        VStack(spacing: 8) {
                            MiniKeyboard(theme: theme)
                                .frame(width: 150, height: 104)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(on ? AnyShapeStyle(Brand.gradient) : AnyShapeStyle(Color.white.opacity(0.1)), lineWidth: on ? 3 : 1))
                                .scaleEffect(on ? 1.0 : 0.96)
                            Text(theme.name)
                                .font(.system(size: 13, weight: on ? .bold : .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(on ? 1 : 0.6))
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
        }
    }
}

/// A small drawing of the keyboard in a theme.
struct MiniKeyboard: View {
    let theme: KeyboardTheme

    var body: some View {
        ZStack {
            theme.backgroundGradient
            VStack(spacing: 5) {
                HStack(spacing: 4) {
                    Capsule().fill(theme.accentGradient).frame(width: 22, height: 10)
                    Capsule().fill(theme.specialKey).frame(width: 18, height: 10)
                    Capsule().fill(theme.specialKey).frame(width: 18, height: 10)
                    Spacer()
                    Capsule().fill(theme.specialKey).frame(width: 24, height: 10)
                }
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(theme.key.opacity(theme.isDark ? 0.6 : 0.85))
                    .frame(height: 16)
                    .overlay(alignment: .leading) {
                        Capsule().fill(theme.accentGradient).frame(width: 50, height: 4).padding(.leading, 6)
                    }
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: 3) {
                        ForEach(0..<(row == 1 ? 9 : 10), id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 2.5, style: .continuous).fill(theme.key).frame(height: 13)
                        }
                    }
                    .padding(.horizontal, row == 1 ? 6 : 0)
                }
            }
            .padding(8)
        }
    }
}
