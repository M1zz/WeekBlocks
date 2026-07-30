import Foundation
import SwiftUI
import SwiftData

@Model
final class Routine {
    var name: String = ""
    var iconName: String = "calendar"
    var kindRaw: String = RoutineKind.fixed.rawValue
    var colorName: String = "blue"

    // For .fixed
    var dayMask: Int = 0
    var startHour: Double = 0
    var durationHours: Double = 1

    // For .quota
    var weeklyHours: Double = 0

    var sortIndex: Int = 0
    var createdAt: Date = Date()

    // Planning fields
    var executionNotes: String = ""
    var premortemFailScenario: String = ""
    var premortemPrevention: String = ""

    init(name: String,
         iconName: String = "calendar",
         kind: RoutineKind,
         colorName: String = "blue",
         dayMask: Int = 0,
         startHour: Double = 0,
         durationHours: Double = 1,
         weeklyHours: Double = 0,
         sortIndex: Int = 0)
    {
        self.name = name
        self.iconName = iconName
        self.kindRaw = kind.rawValue
        self.colorName = colorName
        self.dayMask = dayMask
        self.startHour = startHour
        self.durationHours = durationHours
        self.weeklyHours = weeklyHours
        self.sortIndex = sortIndex
        self.createdAt = Date()
    }

    var kind: RoutineKind {
        get { RoutineKind(rawValue: kindRaw) ?? .fixed }
        set { kindRaw = newValue.rawValue }
    }

    var selectedDays: Set<DayOfWeek> {
        get { Set(DayOfWeek.allCases.filter { dayMask & (1 << $0.rawValue) != 0 }) }
        set { dayMask = newValue.reduce(0) { $0 | (1 << $1.rawValue) } }
    }

    var totalWeeklyHours: Double {
        switch kind {
        case .fixed:
            let count = (0..<7).filter { dayMask & (1 << $0) != 0 }.count
            return Double(count) * durationHours
        case .quota:
            return weeklyHours
        }
    }

    var scheduleDescription: String {
        switch kind {
        case .fixed:
            let days = DayOfWeek.allCases
                .filter { dayMask & (1 << $0.rawValue) != 0 }
                .map(\.shortLabel)
                .joined(separator: "·")
            let start = formatHour(startHour)
            let end = formatHour(startHour + durationHours)
            return days.isEmpty ? "요일 미지정" : "\(days) \(start)–\(end)"
        case .quota:
            return String(format: "주 %.1fh · 시간 유연", weeklyHours)
        }
    }

    var displayColor: Color { paletteColor(colorName) }
}

/// 팔레트 색상 이름 → SwiftUI Color (Routine·BacklogCategory 공용)
func paletteColor(_ name: String) -> Color {
    switch name {
    case "blue":   return .blue
    case "indigo": return .indigo
    case "purple": return .purple
    case "pink":   return .pink
    case "red":    return .red
    case "orange": return .orange
    case "yellow": return Color(red: 0.85, green: 0.7, blue: 0)
    case "green":  return .green
    case "teal":   return .teal
    case "cyan":   return .cyan
    default:       return .accentColor
    }
}

// Available color options for the picker
let routineColorOptions: [(name: String, color: Color)] = [
    ("blue",   .blue),
    ("indigo", .indigo),
    ("purple", .purple),
    ("pink",   .pink),
    ("red",    .red),
    ("orange", .orange),
    ("yellow", Color(red: 0.85, green: 0.7, blue: 0)),
    ("green",  .green),
    ("teal",   .teal),
    ("cyan",   .cyan),
]
