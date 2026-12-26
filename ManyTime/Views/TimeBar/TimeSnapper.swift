import Foundation

struct TimeSnapper {
  static let increment: TimeInterval = 5 * 60
  static let halfHourRange: TimeInterval = 15 * 60
  static let currentTimeRange: TimeInterval = 15 * 60
  static let backwardTolerance: TimeInterval = 60
  static let maxAdjustmentRatio = 0.5
  static let slowReleaseThreshold: TimeInterval = 60

  var currentDate: Date
  var hourStart = Date(timeIntervalSinceReferenceDate: 0)

  func settledTime(for target: Date, releasedAt release: Date) -> Date {
    let coast = target.timeIntervalSince(release)
    guard abs(coast) >= Self.slowReleaseThreshold else {
      return nearestSettledTime(to: target)
    }

    let sign: TimeInterval = coast > 0 ? 1 : -1
    let isAhead = { (time: Date) in
      sign * time.timeIntervalSince(release) > -Self.backwardTolerance
    }
    let maxAdjustment = abs(coast) * Self.maxAdjustmentRatio

    let currentTimePull = max(Self.increment / 2, min(maxAdjustment, Self.currentTimeRange))
    if abs(target.timeIntervalSince(currentDate)) <= currentTimePull, isAhead(currentDate) {
      return currentDate
    }

    let halfHourPull = min(maxAdjustment, Self.halfHourRange)
    let halfHour = nearestMark(to: target, every: 30 * 60, where: isAhead)
    if let halfHour, abs(halfHour.timeIntervalSince(target)) <= halfHourPull {
      return halfHour
    }

    return nearestMark(to: target, every: Self.increment, where: isAhead) ?? target
  }

  func steppedTime(from time: Date, later: Bool) -> Date {
    let marks = time.timeIntervalSince(hourStart) / Self.increment
    let nextMark = later ? marks.rounded(.down) + 1 : marks.rounded(.up) - 1
    let next = hourStart.addingTimeInterval(nextMark * Self.increment)

    let currentMinute = currentDate.startOfMinute
    let sign: TimeInterval = later ? 1 : -1
    let isCurrentOnTheWay =
      sign * currentMinute.timeIntervalSince(time) > 0 && sign * next.timeIntervalSince(currentMinute) > 0
    return isCurrentOnTheWay ? currentDate : next
  }

  private func nearestSettledTime(to time: Date) -> Date {
    if abs(time.timeIntervalSince(currentDate)) <= Self.increment / 2 {
      return currentDate
    }
    return nearestMark(to: time, every: Self.increment) ?? time
  }

  private func nearestMark(
    to time: Date, every spacing: TimeInterval, where isAllowed: (Date) -> Bool = { _ in true }
  ) -> Date? {
    let marks = time.timeIntervalSince(hourStart) / spacing
    return [marks.rounded(.down), marks.rounded(.up)]
      .map { hourStart.addingTimeInterval($0 * spacing) }
      .filter(isAllowed)
      .min { abs($0.timeIntervalSince(time)) < abs($1.timeIntervalSince(time)) }
  }
}

extension Date {
  var startOfMinute: Date {
    Calendar.current.dateInterval(of: .minute, for: self)?.start ?? self
  }
}
