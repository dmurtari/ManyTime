import Foundation
import Testing

@testable import ManyTime

struct TimeSnapperTests {
  private func time(_ clock: String) -> Date {
    let seconds = clock.count == 5 ? ":00" : ""
    return try! Date("2026-05-10T\(clock)\(seconds)Z", strategy: .iso8601)
  }

  private func settle(
    _ target: String,
    from release: String,
    now: String = "18:00",
    hourStart: Date = Date(timeIntervalSinceReferenceDate: 0)
  ) -> Date {
    TimeSnapper(currentDate: time(now), hourStart: hourStart)
      .settledTime(for: time(target), releasedAt: time(release))
  }

  @Test(arguments: [
    ("12:41", "12:40"),
    ("12:42:29", "12:40"),
    ("12:42:31", "12:45"),
    ("12:44", "12:45"),
    ("12:45", "12:45"),
  ])
  func slowReleaseRoundsToNearest(release: String, expected: String) {
    #expect(settle(release, from: release) == time(expected))
  }

  @Test(arguments: [
    ("12:42:20", "12:41:30", "12:40"),
    ("12:42:40", "12:43:30", "12:45"),
  ])
  func smallCoastRoundsToNearest(target: String, release: String, expected: String) {
    #expect(settle(target, from: release) == time(expected))
  }

  @Test(arguments: [
    ("12:43", "12:41", "12:45"),
    ("12:42", "12:44", "12:40"),
  ])
  func flingRoundsInItsDirection(target: String, release: String, expected: String) {
    #expect(settle(target, from: release) == time(expected))
  }

  @Test(arguments: [
    ("12:34", "12:00", "12:30"),
    ("12:24", "12:08", "12:30"),
    ("12:18:24", "12:04", "12:20"),
  ])
  func flingSnapsToHalfHourWithinHalfItsCoast(target: String, release: String, expected: String) {
    #expect(settle(target, from: release) == time(expected))
  }

  @Test(arguments: [
    ("12:38", "12:36"),
    ("12:34", "12:36"),
    ("12:38:31", "12:40"),
    ("12:33:29", "12:35"),
  ])
  func slowReleasePullsToNearbyCurrentTime(release: String, expected: String) {
    #expect(settle(release, from: release, now: "12:36") == time(expected))
  }

  @Test func flingPrefersCurrentTimeOverHalfHour() {
    #expect(settle("12:30", from: "12:00", now: "12:35") == time("12:35"))
  }

  @Test func halfHoursFollowTheLocalHour() {
    #expect(settle("13:16", from: "12:00", hourStart: time("11:15")) == time("13:15"))
  }
}

struct TimeSnapperStepTests {
  private func time(_ clock: String) -> Date {
    let seconds = clock.count == 5 ? ":00" : ""
    return try! Date("2026-05-10T\(clock)\(seconds)Z", strategy: .iso8601)
  }

  private func step(_ from: String, later: Bool, now: String = "18:00") -> Date {
    TimeSnapper(currentDate: time(now)).steppedTime(from: time(from), later: later)
  }

  @Test(arguments: [
    ("12:41", true, "12:45"),
    ("12:41", false, "12:40"),
    ("12:45", true, "12:50"),
    ("12:45", false, "12:40"),
    ("12:59:30", true, "13:00"),
  ])
  func stepsToNextMark(from: String, later: Bool, expected: String) {
    #expect(step(from, later: later) == time(expected))
  }

  @Test(arguments: [
    ("12:35", true, "12:37"),
    ("12:40", false, "12:37"),
    ("12:37", true, "12:40"),
    ("12:37", false, "12:35"),
  ])
  func stopsAtCurrentTimeOnTheWay(from: String, later: Bool, expected: String) {
    #expect(step(from, later: later, now: "12:37") == time(expected))
  }

  @Test(arguments: [(true, "12:40"), (false, "12:35")])
  func leavesTheCurrentMinute(later: Bool, expected: String) {
    #expect(step("12:37", later: later, now: "12:37:50") == time(expected))
  }
}
