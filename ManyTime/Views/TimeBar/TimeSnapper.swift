import Foundation

struct TimeSnapper {
  enum Direction {
    case earlier
    case later
  }

  static let increment: TimeInterval = 5 * 60
  static let halfHourRange: TimeInterval = 15 * 60
  static let currentTimeRange: TimeInterval = 15 * 60
  static let backwardTolerance: TimeInterval = 60
  static let maxAdjustmentRatio = 0.5

  var currentDate: Date
  var hourStart = Date(timeIntervalSinceReferenceDate: 0)

  func settledTime(for target: Date, releasedAt release: Date, direction: Direction) -> Date {
    let sign: TimeInterval = direction == .later ? 1 : -1
    let isAhead = { (time: Date) in
      sign * time.timeIntervalSince(release) > -Self.backwardTolerance
    }
    let maxAdjustment = abs(target.timeIntervalSince(release)) * Self.maxAdjustmentRatio

    let currentTimePull = max(Self.increment / 2, min(maxAdjustment, Self.currentTimeRange))
    if abs(target.timeIntervalSince(currentDate)) <= currentTimePull, isAhead(currentDate) {
      return currentDate
    }

    let halfHourPull = min(maxAdjustment, Self.halfHourRange)
    let halfHour = nearestMark(to: target, every: 30 * 60, where: isAhead)
    if let halfHour, abs(halfHour.timeIntervalSince(target)) <= halfHourPull {
      return halfHour
    }

    let furthest = direction == .later ? max(target, release) : min(target, release)
    return nearestMark(to: furthest, every: Self.increment, where: isAhead) ?? furthest
  }

  private func nearestMark(
    to time: Date, every spacing: TimeInterval, where isAllowed: (Date) -> Bool
  ) -> Date? {
    let marks = time.timeIntervalSince(hourStart) / spacing
    return [marks.rounded(.down), marks.rounded(.up)]
      .map { hourStart.addingTimeInterval($0 * spacing) }
      .filter(isAllowed)
      .min { abs($0.timeIntervalSince(time)) < abs($1.timeIntervalSince(time)) }
  }
}
