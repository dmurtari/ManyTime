import Foundation

struct TimeBarTimeline {
  enum EdgeAction {
    case prepend
    case append
    case none
  }

  static let liveModeTolerance: TimeInterval = 5

  private(set) var dates: [Date] = []
  private(set) var calendar: Calendar
  let hourWidth: CGFloat
  let batchSize: Int

  private var edgeThreshold: CGFloat { hourWidth * 5 }
  private var contentWidth: CGFloat { CGFloat(dates.count) * hourWidth }

  init(
    timeZone: TimeZone = .current,
    hourWidth: CGFloat = Constants.TimeBarConstants.timeViewSide,
    batchSize: Int = Int(Constants.TimeBarConstants.timeViewInitialCount)
  ) {
    var calendar = Calendar.current
    calendar.timeZone = timeZone
    self.calendar = calendar
    self.hourWidth = hourWidth
    self.batchSize = batchSize
  }

  mutating func reset(around date: Date, in timeZone: TimeZone) {
    calendar.timeZone = timeZone
    dates = [startOfHour(for: date)]
    append()
    prepend()
  }

  mutating func append() {
    guard let lastDate = dates.last else { return }

    let newDates = (1...batchSize).compactMap {
      calendar.date(byAdding: .hour, value: $0, to: lastDate)
    }
    dates.append(contentsOf: newDates)
  }

  @discardableResult
  mutating func prepend() -> CGFloat {
    guard let firstDate = dates.first else { return 0 }

    let newDates = (1...batchSize).reversed().compactMap {
      calendar.date(byAdding: .hour, value: -$0, to: firstDate)
    }

    dates.insert(contentsOf: newDates, at: 0)
    return CGFloat(newDates.count) * hourWidth
  }

  func scrollOffset(for time: Date, viewWidth: CGFloat) -> CGFloat? {
    guard let startTime = dates.first else { return nil }

    let hoursFromStart = time.timeIntervalSince(startTime) / 3600
    return CGFloat(hoursFromStart) * hourWidth - viewWidth / 2
  }

  func time(atOffset offset: CGFloat, viewWidth: CGFloat) -> Date? {
    guard let startTime = dates.first else { return nil }

    let hoursFromStart = (offset + viewWidth / 2) / hourWidth
    let time = startTime.addingTimeInterval(TimeInterval(hoursFromStart) * 3600)
    return Date(timeIntervalSinceReferenceDate: time.timeIntervalSinceReferenceDate.rounded())
  }

  func snappedOffset(
    _ targetOffset: CGFloat,
    releasedAt releaseOffset: CGFloat,
    direction: TimeSnapper.Direction,
    viewWidth: CGFloat,
    currentDate: Date
  ) -> CGFloat {
    guard let hourStart = dates.first,
      let target = time(atOffset: targetOffset, viewWidth: viewWidth),
      let release = time(atOffset: releaseOffset, viewWidth: viewWidth)
    else {
      return targetOffset
    }

    let snapper = TimeSnapper(currentDate: currentDate, hourStart: hourStart)
    let settled = snapper.settledTime(for: target, releasedAt: release, direction: direction)
    return scrollOffset(for: settled, viewWidth: viewWidth) ?? targetOffset
  }

  func isAtCurrentTime(offset: CGFloat, viewWidth: CGFloat, currentDate: Date) -> Bool {
    guard let time = time(atOffset: offset, viewWidth: viewWidth) else { return false }
    return abs(time.timeIntervalSince(currentDate)) < Self.liveModeTolerance
  }

  func edgeAction(forOffset offset: CGFloat, viewWidth: CGFloat) -> EdgeAction {
    guard !dates.isEmpty else { return .none }

    if offset < edgeThreshold {
      return .prepend
    }

    if offset > contentWidth - viewWidth - edgeThreshold {
      return .append
    }

    return .none
  }

  func hour(of date: Date) -> Int {
    calendar.component(.hour, from: date)
  }

  func startOfHour(for date: Date) -> Date {
    calendar.dateInterval(of: .hour, for: date)?.start ?? date
  }
}
