import Foundation
import Testing

@testable import ManyTime

@MainActor
@Suite("TimeView day offset Tests")
struct TimeViewDayOffsetTests {
  private let newYork = TimeZone(identifier: "America/New_York")!

  private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0, in timeZone: TimeZone) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
  }

  private func offset(_ identifier: String, at date: Date, now: Date? = nil, device: TimeZone) -> Int {
    TimeView.dayOffset(
      for: date, in: TimeZone(identifier: identifier)!, now: now ?? date, deviceTimeZone: device)
  }

  private func label(_ identifier: String, at date: Date, now: Date? = nil, device: TimeZone) -> String {
    String(
      TimeView.readableDate(
        for: date, in: TimeZone(identifier: identifier)!, now: now ?? date, deviceTimeZone: device
      ).characters)
  }

  @Test("Every zone ahead of the device shows +1 late in the evening")
  func lateEveningAllAhead() {
    let lateEvening = date(2026, 12, 22, 23, 30, in: newYork)

    #expect(offset("America/New_York", at: lateEvening, device: newYork) == 0)
    #expect(offset("Europe/London", at: lateEvening, device: newYork) == 1)
    #expect(offset("Europe/Berlin", at: lateEvening, device: newYork) == 1)
    #expect(offset("Asia/Tokyo", at: lateEvening, device: newYork) == 1)
    #expect(offset("Australia/Sydney", at: lateEvening, device: newYork) == 1)
    #expect(offset("America/Los_Angeles", at: lateEvening, device: newYork) == 0)
  }

  @Test("Every zone behind the device shows -1 just after midnight")
  func justAfterMidnightAllBehind() {
    let afterMidnight = date(2026, 12, 23, 0, 30, in: newYork)

    #expect(offset("America/Chicago", at: afterMidnight, device: newYork) == -1)
    #expect(offset("America/Los_Angeles", at: afterMidnight, device: newYork) == -1)
    #expect(offset("Pacific/Honolulu", at: afterMidnight, device: newYork) == -1)
    #expect(offset("Europe/London", at: afterMidnight, device: newYork) == 0)
  }

  @Test("Offsets work across month and year boundaries")
  func monthAndYearBoundaries() {
    let endOfMonth = date(2026, 11, 30, 22, in: newYork)
    #expect(offset("Asia/Tokyo", at: endOfMonth, device: newYork) == 1)

    let endOfYear = date(2026, 12, 31, 22, in: newYork)
    #expect(offset("Asia/Tokyo", at: endOfYear, device: newYork) == 1)

    let startOfYear = date(2027, 1, 1, 1, in: newYork)
    #expect(offset("America/Los_Angeles", at: startOfYear, device: newYork) == -1)
  }

  @Test("Offsets work when the device is not in New York")
  func otherDeviceZone() {
    let tokyo = TimeZone(identifier: "Asia/Tokyo")!
    let earlyMorning = date(2026, 12, 23, 7, in: tokyo)

    #expect(offset("America/New_York", at: earlyMorning, device: tokyo) == -1)
    #expect(offset("Europe/London", at: earlyMorning, device: tokyo) == -1)
    #expect(offset("Asia/Tokyo", at: earlyMorning, device: tokyo) == 0)
  }

  @Test("Date label has a marker on every row with a different day")
  func labelMarkers() {
    let lateEvening = date(2026, 12, 22, 23, 30, in: newYork)

    #expect(label("America/New_York", at: lateEvening, device: newYork) == "Tue, Dec 22")
    #expect(label("Europe/London", at: lateEvening, device: newYork) == "+1 · Wed, Dec 23")
    #expect(label("Asia/Tokyo", at: lateEvening, device: newYork) == "+1 · Wed, Dec 23")

    let afterMidnight = date(2026, 12, 23, 0, 30, in: newYork)
    #expect(label("America/Los_Angeles", at: afterMidnight, device: newYork) == "−1 · Tue, Dec 22")
  }

  @Test("Scrubbing to another day marks every row relative to today, including the device's own zone")
  func scrubbedToTomorrow() {
    let now = date(2026, 12, 22, 7, 13, in: newYork)  // Tuesday
    let scrubbed = date(2026, 12, 23, 11, 20, in: newYork)  // Wednesday

    #expect(offset("America/New_York", at: scrubbed, now: now, device: newYork) == 1)
    #expect(offset("America/Denver", at: scrubbed, now: now, device: newYork) == 1)
    #expect(offset("Asia/Tokyo", at: scrubbed, now: now, device: newYork) == 2)

    #expect(label("America/New_York", at: scrubbed, now: now, device: newYork) == "+1 · Wed, Dec 23")
    #expect(label("Asia/Tokyo", at: scrubbed, now: now, device: newYork) == "+2 · Thu, Dec 24")
  }

  @Test("Scrubbing back to yesterday shows -1")
  func scrubbedToYesterday() {
    let now = date(2026, 12, 22, 7, 13, in: newYork)
    let scrubbed = date(2026, 12, 21, 20, 0, in: newYork)

    #expect(offset("America/New_York", at: scrubbed, now: now, device: newYork) == -1)
    #expect(offset("Asia/Tokyo", at: scrubbed, now: now, device: newYork) == 0)
  }
}
