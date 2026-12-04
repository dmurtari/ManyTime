import Foundation
import Testing

@testable import ManyTime

struct TimeSnapperTests {
  typealias Direction = TimeSnapper.Direction

  private func time(_ clock: String) -> Date {
    let seconds = clock.count == 5 ? ":00" : ""
    return try! Date("2026-05-10T\(clock)\(seconds)Z", strategy: .iso8601)
  }

  private func settle(
    _ target: String,
    from release: String,
    _ direction: Direction,
    now: String = "18:00",
    hourStart: Date = Date(timeIntervalSinceReferenceDate: 0)
  ) -> Date {
    TimeSnapper(currentDate: time(now), hourStart: hourStart)
      .settledTime(for: time(target), releasedAt: time(release), direction: direction)
  }

  @Test(arguments: [
    ("12:44", Direction.later, "12:45"),
    ("12:44", .earlier, "12:40"),
    ("12:40:36", .later, "12:40"),
    ("12:39:24", .earlier, "12:40"),
    ("12:45", .later, "12:45"),
  ])
  func slowReleaseRoundsForward(release: String, direction: Direction, expected: String) {
    #expect(settle(release, from: release, direction) == time(expected))
  }

  @Test(arguments: [
    ("12:34", "12:00", "12:30"),
    ("12:24", "12:08", "12:30"),
    ("12:18:24", "12:04", "12:20"),
  ])
  func flingSnapsToHalfHourWithinHalfItsCoast(target: String, release: String, expected: String) {
    #expect(settle(target, from: release, .later) == time(expected))
  }

  @Test(arguments: [
    ("12:38", Direction.earlier, "12:36"),
    ("12:38", .later, "12:40"),
    ("12:35:30", .later, "12:36"),
    ("12:37:30", .later, "12:40"),
  ])
  func slowReleasePullsForwardToCurrentTime(
    release: String, direction: Direction, expected: String
  ) {
    #expect(settle(release, from: release, direction, now: "12:36") == time(expected))
  }

  @Test func flingPrefersCurrentTimeOverHalfHour() {
    #expect(settle("12:30", from: "12:00", .later, now: "12:35") == time("12:35"))
  }

  @Test func halfHoursFollowTheLocalHour() {
    #expect(settle("13:16", from: "12:00", .later, hourStart: time("11:15")) == time("13:15"))
  }
}
