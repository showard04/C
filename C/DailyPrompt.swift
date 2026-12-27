import Foundation

struct DailyPrompt {
    let id: String
    let item: String
    let deadline: Date

    static func current(at date: Date = Date()) -> DailyPrompt {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.startOfDay(for: date)
        let day = Int(floor(start.timeIntervalSince1970 / 86400))
        let items = [
            "Take a picture with someone you love.",
            "Take a picture of something you find beautiful.",
            "Take a picture of yourself doing something you enjoy.",
            "Capture a moment that made you smile.",
            "Photograph something that reminds you of your childhood.",
            "Capture something you are grateful for.",
            "Take a picture of somewhere you feel at peace.",
            "Photograph something most people would walk past.",
            "Capture a moment you wish could last forever.",
            "Take a picture of something that feels like home.",
            "Photograph something that inspires you.",
            "Capture a little thing that made today better.",
            "Take a picture of something that makes you feel alive.",
            "Photograph something you would miss if it were gone.",
            "Capture an ordinary moment worth remembering.",
            "Take a picture of something you are proud of.",
            "Photograph a place that holds a special memory.",
            "Capture something that brings you comfort.",
            "Take a picture of someone who makes your life better.",
            "Photograph a moment of stillness.",
            "Capture something you never want to forget."
        ]
        return DailyPrompt(id: String(day), item: items[((day % items.count) + items.count) % items.count], deadline: calendar.date(byAdding: .day, value: 1, to: start)!)
    }
}
