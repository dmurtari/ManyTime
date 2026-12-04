import Foundation
import Testing

@testable import ManyTime

struct TimeBarTimelineTests {
  private let utc = TimeZone(identifier: "UTC")!
  private let newYork = TimeZone(identifier: "America/New_York")!

  private func makeTimeline(around date: Date, in timeZone: TimeZone, batchSize: Int = 3)
    -> TimeBarTimeline
  {
    var timeline = TimeBarTimeline(timeZone: timeZone, hourWidth: 30, batchSize: batchSize)
    timeline.reset(around: date, in: timeZone)
    return timeline
  }

  private func date(_ iso: String) -> Date {
    try! Date(iso, strategy: .iso8601)
  }

  private func expectConsecutiveHours(_ dates: [Date]) {
    for (a, b) in zip(dates, dates.dropFirst()) {
      #expect(b.timeIntervalSince(a) == 3600)
    }
  }

  @Test func resetCentersOnStartOfHour() {
    let timeline = makeTimeline(around: date("2026-05-10T14:23:45Z"), in: utc)

    #expect(timeline.dates.count == 7)
    #expect(timeline.dates[3] == date("2026-05-10T14:00:00Z"))
    #expect(timeline.dates.first == date("2026-05-10T11:00:00Z"))
    #expect(timeline.dates.last == date("2026-05-10T17:00:00Z"))
    expectConsecutiveHours(timeline.dates)
  }

  @Test func appendAndPrependExtendTimeline() {
    var timeline = makeTimeline(around: date("2026-05-10T14:00:00Z"), in: utc)

    timeline.append()
    #expect(timeline.dates.count == 10)
    #expect(timeline.dates.last == date("2026-05-10T20:00:00Z"))

    let addedWidth = timeline.prepend()
    #expect(addedWidth == 90)
    #expect(timeline.dates.count == 13)
    #expect(timeline.dates.first == date("2026-05-10T08:00:00Z"))
    expectConsecutiveHours(timeline.dates)
  }

  @Test func emptyTimelineIsInert() {
    var timeline = TimeBarTimeline(timeZone: utc, hourWidth: 30, batchSize: 3)
    timeline.append()

    #expect(timeline.prepend() == 0)
    #expect(timeline.dates.isEmpty)
    #expect(timeline.scrollOffset(for: .now, viewWidth: 300) == nil)
    #expect(timeline.time(atOffset: 0, viewWidth: 300) == nil)
    #expect(timeline.edgeAction(forOffset: 0, viewWidth: 300) == .none)
    #expect(
      timeline.snappedOffset(
        42, releasedAt: 0, direction: .later, viewWidth: 300, currentDate: .now) == 42)
    #expect(!timeline.isAtCurrentTime(offset: 0, viewWidth: 300, currentDate: .now))
  }

  @Test(arguments: [
    ("Asia/Kolkata", "2026-05-10T14:20:00Z", "2026-05-10T13:30:00Z"),
    ("Asia/Kathmandu", "2026-05-10T14:20:00Z", "2026-05-10T14:15:00Z"),
  ])
  func hoursAlignToNonWholeHourOffsets(identifier: String, input: String, expectedSeed: String) {
    let timeZone = TimeZone(identifier: identifier)!
    let timeline = makeTimeline(around: date(input), in: timeZone)

    #expect(timeline.dates[3] == date(expectedSeed))
    for date in timeline.dates {
      #expect(timeline.calendar.component(.minute, from: date) == 0)
    }
  }

  @Test func springForwardSkipsAnHour() {
    // 2026-03-08 02:00 EST jumps to 03:00 EDT
    let timeline = makeTimeline(around: date("2026-03-08T06:30:00Z"), in: newYork, batchSize: 2)

    expectConsecutiveHours(timeline.dates)
    #expect(timeline.dates.map(timeline.hour(of:)) == [23, 0, 1, 3, 4])
  }

  @Test func fallBackRepeatsAnHour() {
    // 2026-11-01 02:00 EDT falls back to 01:00 EST
    let timeline = makeTimeline(around: date("2026-11-01T05:30:00Z"), in: newYork, batchSize: 2)

    expectConsecutiveHours(timeline.dates)
    #expect(timeline.dates.map(timeline.hour(of:)) == [23, 0, 1, 1, 2])
  }

  @Test func resetSwitchesTimeZone() {
    var timeline = makeTimeline(around: date("2026-05-10T14:00:00Z"), in: utc)
    timeline.reset(around: date("2026-05-10T14:00:00Z"), in: newYork)

    #expect(timeline.calendar.timeZone == newYork)
    #expect(timeline.hour(of: timeline.dates[3]) == 10)
  }

  @Test func scrollOffsetCentersTime() {
    let timeline = makeTimeline(around: date("2026-05-10T14:00:00Z"), in: utc)
    let start = timeline.dates[0]

    let offset = timeline.scrollOffset(for: start.addingTimeInterval(2.5 * 3600), viewWidth: 300)
    #expect(offset == 2.5 * 30 - 150)
  }

  @Test(arguments: [0.0, 1234.0, 3 * 3600.0, 5.75 * 3600.0], [100.0, 300.0, 390.0])
  func scrollOffsetAndTimeRoundTrip(secondsFromStart: Double, viewWidth: Double) throws {
    let timeline = makeTimeline(around: date("2026-05-10T14:00:00Z"), in: utc)
    let time = timeline.dates[0].addingTimeInterval(secondsFromStart)

    let offset = try #require(timeline.scrollOffset(for: time, viewWidth: viewWidth))
    let roundTripped = try #require(timeline.time(atOffset: offset, viewWidth: viewWidth))
    #expect(abs(roundTripped.timeIntervalSince(time)) < 0.001)
  }

  @Test func startOfHourTruncates() {
    let timeline = TimeBarTimeline(timeZone: utc)
    #expect(timeline.startOfHour(for: date("2026-05-10T14:59:59Z")) == date("2026-05-10T14:00:00Z"))
  }

  @Test(arguments: [
    (0.0, TimeBarTimeline.EdgeAction.prepend),
    (149.0, .prepend),
    (150.0, .none),
    (420.0, .none),
    (421.0, .append),
  ])
  func edgeActionNearEdges(offset: Double, expected: TimeBarTimeline.EdgeAction) {
    let timeline = makeTimeline(around: date("2026-05-10T14:00:00Z"), in: utc, batchSize: 10)
    #expect(timeline.edgeAction(forOffset: offset, viewWidth: 60) == expected)
  }

  @Test func snapsToLocalHalfHourInNonWholeHourZone() throws {
    let kathmandu = TimeZone(identifier: "Asia/Kathmandu")!
    let timeline = makeTimeline(around: date("2026-05-10T14:20:00Z"), in: kathmandu)
    let offset = try #require(
      timeline.scrollOffset(for: date("2026-05-10T13:16:00Z"), viewWidth: 300))

    let snapped = timeline.snappedOffset(
      offset,
      releasedAt: offset - 60,
      direction: .later,
      viewWidth: 300,
      currentDate: date("2026-05-12T00:00:00Z")
    )
    #expect(timeline.time(atOffset: snapped, viewWidth: 300) == date("2026-05-10T13:15:00Z"))
  }

  @Test(arguments: [(3.0, true), (-3.0, true), (60.0, false)])
  func isAtCurrentTimeWithinTolerance(secondsFromNow: Double, expected: Bool) throws {
    let timeline = makeTimeline(around: date("2026-05-10T14:00:00Z"), in: utc)
    let now = date("2026-05-10T12:35:00Z")
    let offset = try #require(
      timeline.scrollOffset(for: now.addingTimeInterval(secondsFromNow), viewWidth: 300))

    #expect(timeline.isAtCurrentTime(offset: offset, viewWidth: 300, currentDate: now) == expected)
  }
}
