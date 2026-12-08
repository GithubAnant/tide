import SwiftUI

enum Mode: String, CaseIterable, Codable {
    case focus, relax, sleep, meditate

    var title: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .focus: "scope"
        case .relax: "wind"
        case .sleep: "moon.stars.fill"
        case .meditate: "leaf.fill"
        }
    }

    var tint: Color {
        switch self {
        case .focus: Color(red: 0.37, green: 0.94, blue: 0.67)
        case .relax: Color(red: 0.42, green: 0.84, blue: 1)
        case .sleep: Color(red: 0.72, green: 0.65, blue: 1)
        case .meditate: Color(red: 1, green: 0.78, blue: 0.43)
        }
    }

    var plan: Plan {
        switch self {
        case .focus: .pomodoro(focus: 1500, short: 300, long: 900, longEvery: 4)
        case .relax: .timer(900)
        case .sleep: .timer(1800)
        case .meditate: .timer(600)
        }
    }

    var activities: [Activity] { Activity.all.filter { $0.mode == self } }
}

struct Activity: Identifiable, Hashable {
    let id: String
    let mode: Mode
    let title: String
    let defaultPlaylist: String

    private init(_ mode: Mode, _ id: String, _ title: String, _ playlistID: String) {
        self.mode = mode
        self.id = id
        self.title = title
        self.defaultPlaylist = "spotify:playlist:\(playlistID)"
    }

    static let all: [Activity] = [
        Activity(.focus, "deep-work", "Deep Work", "37i9dQZF1DWZeKCadgRdKQ"),
        Activity(.focus, "creativity", "Creativity", "37i9dQZF1DWXLeA8Omikj7"),
        Activity(.focus, "learning", "Learning", "37i9dQZF1DX9sIqqvKsjG8"),
        Activity(.focus, "light-work", "Light Work", "37i9dQZF1DX8Uebhn9wzrS"),
        Activity(.focus, "motivation", "Motivation", "37i9dQZF1DX8NTLI2TtZa6"),
        Activity(.relax, "recharge", "Recharge", "37i9dQZF1DX3Ogo9pFvBkY"),
        Activity(.relax, "destress", "Destress", "37i9dQZF1DX4sWSpwq3LiO"),
        Activity(.relax, "chill", "Chill", "37i9dQZF1DWWQRwui0ExPn"),
        Activity(.relax, "unwind", "Unwind", "37i9dQZF1DWU0ScTcjJBdj"),
        Activity(.sleep, "wind-down", "Wind Down", "37i9dQZF1DX8ymr6UES7vc"),
        Activity(.sleep, "deep-sleep", "Deep Sleep", "37i9dQZF1DWYcDQ1hSjOpY"),
        Activity(.sleep, "power-nap", "Power Nap", "37i9dQZF1DWZd79rJ6a7lp"),
        Activity(.meditate, "guided", "Guided", "37i9dQZF1DWZqd5JICZI0u"),
        Activity(.meditate, "unguided", "Unguided", "37i9dQZF1DX4PP3DA4J0N8")
    ]
}
