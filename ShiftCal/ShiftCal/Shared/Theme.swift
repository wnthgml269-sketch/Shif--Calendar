import SwiftUI
import UIKit

func parseHex(_ hex: String) -> (Double, Double, Double) {
    var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.hasPrefix("#") { s.removeFirst() }
    var v: UInt64 = 0
    Scanner(string: s).scanHexInt64(&v)
    let r = Double((v >> 16) & 0xFF) / 255.0
    let g = Double((v >> 8) & 0xFF) / 255.0
    let b = Double(v & 0xFF) / 255.0
    return (r, g, b)
}

extension Color {
    init(hex: String) {
        let c = parseHex(hex)
        self.init(.sRGB, red: c.0, green: c.1, blue: c.2, opacity: 1)
    }

    func toHex() -> String {
        let ui = UIColor(self)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        let ri = Int((r * 255).rounded())
        let gi = Int((g * 255).rounded())
        let bi = Int((b * 255).rounded())
        return String(format: "#%02X%02X%02X", ri, gi, bi)
    }
}

enum Theme {
    /// 빨간 날(일요일/공휴일) 색
    static let red = Color(hex: "#E5484D")

    /// 배경색 위에서 잘 읽히는 글자색 (밝은 배경이면 검정, 어두우면 흰색)
    static func textColor(onHex hex: String) -> Color {
        let c = parseHex(hex)
        let lum = 0.299 * c.0 + 0.587 * c.1 + 0.114 * c.2
        return lum > 0.62 ? Color(hex: "#1C1C1E") : Color.white
    }

    /// 새로 추가할 때 쓰는 기본 색 후보
    static let palette = ["#5B8DEF", "#F28B54", "#3FB68B", "#E86F9A", "#9B7BE8", "#E0B341", "#8E99A8"]
}

/// 문자열(hex) 값을 ColorPicker 에 연결하기 위한 바인딩
func hexBinding(_ source: Binding<String>) -> Binding<Color> {
    Binding<Color>(
        get: { Color(hex: source.wrappedValue) },
        set: { source.wrappedValue = $0.toHex() }
    )
}

/// 달력 칸에 들어가는 작은 근무 표시 (연한 색 바탕 + 진한 글씨)
struct ShiftTag: View {
    let type: ShiftType
    var size: CGFloat = 9

    var body: some View {
        Text(type.name)
            .font(.system(size: size, weight: .bold, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundColor(Color.primary.opacity(0.85))
            .padding(.horizontal, 4)
            .padding(.vertical, 1.5)
            .background(Color(hex: type.colorHex).opacity(0.38), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}

/// 시간(분)을 DatePicker 에 연결하기 위한 바인딩
func timeBinding(_ source: Binding<Int?>, fallback: Int) -> Binding<Date> {
    Binding<Date>(
        get: { Fmt.date(fromMinutes: source.wrappedValue ?? fallback) },
        set: { source.wrappedValue = Fmt.minutes(from: $0) }
    )
}

/// 근무 이름이 들어간 둥근 알약
struct ShiftPill: View {
    let type: ShiftType
    var fontSize: CGFloat = 12
    var fill: Bool = true

    var body: some View {
        Text(type.name)
            .font(.system(size: fontSize, weight: .bold, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundColor(Theme.textColor(onHex: type.colorHex))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color(hex: type.colorHex), in: Capsule())
    }
}
