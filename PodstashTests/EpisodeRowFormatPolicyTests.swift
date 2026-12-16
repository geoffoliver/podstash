//
//  EpisodeRowFormatPolicyTests.swift
//  PodstashTests
//

import Foundation
import Testing
@testable import Podstash

@Suite("EpisodeRowFormatPolicy")
struct EpisodeRowFormatPolicyTests {

    // MARK: compactDuration

    @Test("Hours and minutes render as \"1h 5m\"")
    func hoursAndMinutes() {
        #expect(EpisodeRowFormatPolicy.compactDuration(3900) == "1h 5m")
    }

    @Test("Whole hours drop the minutes part")
    func wholeHours() {
        #expect(EpisodeRowFormatPolicy.compactDuration(7200) == "2h")
    }

    @Test("Under an hour renders minutes only")
    func minutesOnly() {
        #expect(EpisodeRowFormatPolicy.compactDuration(45 * 60) == "45m")
    }

    @Test("Leftover seconds round to the nearest minute")
    func roundsSeconds() {
        #expect(EpisodeRowFormatPolicy.compactDuration(44 * 60 + 31) == "45m")
        #expect(EpisodeRowFormatPolicy.compactDuration(3600 + 4 * 60 + 29) == "1h 4m")
    }

    @Test("Anything under a minute shows as 1m rather than 0m")
    func underAMinute() {
        #expect(EpisodeRowFormatPolicy.compactDuration(20) == "1m")
        #expect(EpisodeRowFormatPolicy.compactDuration(0) == "1m")
    }

    // MARK: playButtonLabel

    @Test("Unstarted episode shows its full duration")
    func playLabelUnstarted() {
        #expect(EpisodeRowFormatPolicy.playButtonLabel(duration: 3900, position: 0) == "1h 5m")
    }

    @Test("Partially played episode shows time left")
    func playLabelPartial() {
        #expect(EpisodeRowFormatPolicy.playButtonLabel(duration: 3600, position: 1200) == "40m left")
    }

    @Test("Unknown duration has no time label")
    func playLabelNoDuration() {
        #expect(EpisodeRowFormatPolicy.playButtonLabel(duration: nil, position: 0) == nil)
        #expect(EpisodeRowFormatPolicy.playButtonLabel(duration: 0, position: 0) == nil)
    }

    @Test("Position past the end clamps to the minimum label rather than going negative")
    func playLabelPastEnd() {
        #expect(EpisodeRowFormatPolicy.playButtonLabel(duration: 600, position: 900) == "1m left")
    }

    // MARK: relativeDate

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/Denver")!
        return cal
    }
    private let locale = Locale(identifier: "en_US")

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    @Test("Under a minute ago is \"Now\"")
    func relativeNow() {
        let now = date(2026, 12, 16)
        #expect(EpisodeRowFormatPolicy.relativeDate(now.addingTimeInterval(-30), now: now, calendar: calendar, locale: locale) == "Now")
    }

    @Test("Future dates (clock skew in feeds) are treated as \"Now\"")
    func relativeFuture() {
        let now = date(2026, 12, 16)
        #expect(EpisodeRowFormatPolicy.relativeDate(now.addingTimeInterval(600), now: now, calendar: calendar, locale: locale) == "Now")
    }

    @Test("Minutes ago")
    func relativeMinutes() {
        let now = date(2026, 12, 16)
        #expect(EpisodeRowFormatPolicy.relativeDate(now.addingTimeInterval(-25 * 60), now: now, calendar: calendar, locale: locale) == "25m ago")
    }

    @Test("Hours ago")
    func relativeHours() {
        let now = date(2026, 12, 16)
        #expect(EpisodeRowFormatPolicy.relativeDate(now.addingTimeInterval(-5 * 3600), now: now, calendar: calendar, locale: locale) == "5h ago")
    }

    @Test("Days ago, up to six days")
    func relativeDays() {
        let now = date(2026, 12, 16)
        #expect(EpisodeRowFormatPolicy.relativeDate(date(2026, 12, 13), now: now, calendar: calendar, locale: locale) == "3d ago")
        #expect(EpisodeRowFormatPolicy.relativeDate(date(2026, 12, 10), now: now, calendar: calendar, locale: locale) == "6d ago")
    }

    @Test("A week or more ago in the same year shows month and day")
    func relativeSameYear() {
        let now = date(2026, 12, 16)
        #expect(EpisodeRowFormatPolicy.relativeDate(date(2026, 12, 6), now: now, calendar: calendar, locale: locale) == "Dec 6")
    }

    @Test("A previous year includes the year")
    func relativePreviousYear() {
        let now = date(2026, 12, 16)
        #expect(EpisodeRowFormatPolicy.relativeDate(date(2025, 11, 29), now: now, calendar: calendar, locale: locale) == "Nov 29, 2025")
    }
}
