import SwiftUI

enum Theme {
    static let background = pair(0xF3F4F2, 0x171A19)
    static let card = pair(0xFFFFFF, 0x222725)
    static let control = pair(0xE4E8E3, 0x2A302D)
    static let line = pair(0xE3E6E1, 0x333936)
    static let text = pair(0x1A1D1B, 0xECEEEB)
    static let secondary = pair(0x5F665F, 0xA0A7A2)
    static let accent = pair(0x48664D, 0xA3B8A0)
    static let onAccent = pair(0xFFFFFF, 0x171A19)
    static let income = pair(0x1F7D53, 0x52B183)
    static let expense = pair(0xB3261E, 0xE0675F)
    static let saving = pair(0x2F6FAB, 0x689DDA)
    static let investment = pair(0x8F6212, 0xC2913F)
    static let purple = pair(0x7D4F99, 0xB389C9)
    static let orange = pair(0xB0531F, 0xE08A5F)

    static let margin: CGFloat = 20
    static let inset: CGFloat = 16
    static let gap: CGFloat = 14
    static let radius: CGFloat = 18
    static let row: CGFloat = 50
    static let bar: CGFloat = 58

    private static func pair(_ light: Int, _ dark: Int) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(value >> 16) / 255,
                           green: CGFloat((value >> 8) & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }
}

extension ProjectColor {
    var tint: Color {
        switch self {
        case .green: Theme.accent
        case .blue: Theme.saving
        case .ochre: Theme.investment
        case .purple: Theme.purple
        case .orange: Theme.orange
        }
    }
}

struct Panel<Content: View>: View {
    var title: String?
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.secondary)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 12)
                    .padding(.bottom, 4)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.inset)
        .padding(.vertical, 4)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.radius))
    }
}

struct CheckButton: View {
    let title: String
    let done: Bool
    var color = Theme.accent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .strokeBorder(color, lineWidth: 2)
                .background(Circle().fill(done ? color : .clear))
                .overlay {
                    if done {
                        Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(Theme.onAccent)
                    }
                }
                .frame(width: 22, height: 22)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .padding(.leading, -11)
        .accessibilityLabel(done ? "Desmarcar \(title)" : "Completar \(title)")
        .accessibilityValue(done ? "Hecho" : "Pendiente")
    }
}

extension View {
    func pageTitle() -> some View {
        font(.title.bold()).accessibilityAddTraits(.isHeader).padding(.leading, 4)
    }

    func panelRow() -> some View {
        frame(maxWidth: .infinity, minHeight: Theme.row, alignment: .leading)
            .contentShape(Rectangle())
    }
}
