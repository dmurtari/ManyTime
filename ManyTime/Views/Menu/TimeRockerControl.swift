//
//  TimeRockerControl.swift
//  ManyTime
//
//  Created by Domenic Murtari on 2026/07/30.
//

import Combine
import SwiftUI

struct TimeRockerControl: View {
  @Environment(TimeManager.self) private var timeManager

  @State private var rockerOffset: CGFloat = 0
  @State private var isDragging = false
  @State private var scrollCancellable: AnyCancellable?

  @State private var dragStartOffset: CGFloat = 0
  @State private var dragBaseTime: Date = Date()
  @State private var cumulativePixels: CGFloat = 0
  @State private var scrubbedHour: Date?
  @State private var lastHourTickAt: Date?
  @State private var isPastCurrentTime: Bool?
  @State private var travelLimit: CGFloat =
    (Constants.AppViewConstants.timeMenuWidth / 2) - Self.rockerRadius - 2

  #if os(macOS)
    private static let controlHeight: CGFloat = 20
  #else
    private static let controlHeight: CGFloat = 30
  #endif
  private static let rockerRadius: CGFloat = (Self.controlHeight / 2) - 2
  private static let scrollTickInterval: Double = 1 / 60
  private static let minHourTickInterval: TimeInterval = 0.06
  private static let settleCoastDuration: TimeInterval = 1 / 30

  var body: some View {
    GeometryReader { geometry in
      ZStack {
        Rectangle()
          .foregroundStyle(Color.secondary.opacity(0.2))
          .cornerRadius(Self.controlHeight / 2)

        RoundedRectangle(cornerRadius: Self.controlHeight / 2)
          .strokeBorder(style: StrokeStyle(lineWidth: 1))
          .foregroundStyle(Color.primary.opacity(0.1))

        Circle()
          .fill(.white.opacity(isDragging ? 0.85 : 1))
          .shadow(color: .black.opacity(isDragging ? 0 : 0.3), radius: 1.5, y: 0.5)
          .frame(width: Self.rockerRadius * 2, height: Self.rockerRadius * 2)
          .glassEffect(isDragging ? .regular.interactive() : .identity, in: .circle)
          .scaleEffect(isDragging ? 1.3 : 1)
          .animation(.smooth(duration: 0.2), value: isDragging)
          .offset(x: rockerOffsetClamped)
      }
      .gesture(dragGesture(in: geometry))
      .onChange(of: isDragging) { _, newValue in
        if !newValue {
          stopContinuousScrolling()
          centerRocker()
        }
      }
    }
    .frame(height: Self.controlHeight)
    .timeScrubFeedback(hour: scrubbedHour, isPastCurrentTime: isPastCurrentTime)
  }

  private var rockerOffsetClamped: CGFloat {
    min(max(rockerOffset, -travelLimit), travelLimit)
  }

  private var scrollPixelsPerTick: CGFloat {
    let speedMultiplier: CGFloat = 0.3
    let normalized = rockerOffsetClamped / travelLimit
    let curved = normalized * abs(normalized)
    return curved * travelLimit * speedMultiplier
  }

  private func dragGesture(in geometry: GeometryProxy) -> some Gesture {
    let travel = geometry.size.width / 2 - Self.rockerRadius - 2

    return DragGesture(minimumDistance: 0)
      .onChanged { value in
        travelLimit = travel
        let centerX = geometry.size.width / 2

        if !isDragging {
          isDragging = true

          let target = min(max(value.location.x - centerX, -travel), travel)
          dragStartOffset = target
          rockerOffset = target

          dragBaseTime = timeManager.displayDate
          cumulativePixels = 0
          startContinuousScrolling()
          return
        }

        rockerOffset = min(max(dragStartOffset + value.translation.width, -travel), travel)
      }
      .onEnded { _ in
        isDragging = false
        stopContinuousScrolling()
        settleTime()
      }
  }

  private func startContinuousScrolling() {
    scrollCancellable?.cancel()
    scrollCancellable = Timer.publish(every: Self.scrollTickInterval, on: .main, in: .common)
      .autoconnect()
      .sink { [self] _ in
        cumulativePixels += scrollPixelsPerTick

        let hoursOffset = cumulativePixels / Constants.TimeBarConstants.timeViewSide
        let newTime = dragBaseTime.addingTimeInterval(hoursOffset * 3600)
        timeManager.setFixedTime(newTime)
        updateScrubFeedback(for: newTime)
      }
  }

  private func updateScrubFeedback(for time: Date) {
    isPastCurrentTime = time >= timeManager.currentDate

    let now = Date()
    let hour = Calendar.current.dateInterval(of: .hour, for: time)?.start
    guard hour != scrubbedHour else { return }

    if let lastHourTickAt, now.timeIntervalSince(lastHourTickAt) < Self.minHourTickInterval {
      return
    }

    scrubbedHour = hour
    lastHourTickAt = now
  }

  private func settleTime() {
    guard case .fixed(let date) = timeManager.timeMode else { return }

    let secondsPerTick = scrollPixelsPerTick / Constants.TimeBarConstants.timeViewSide * 3600
    let projectedCoast = TimeInterval(secondsPerTick) / Self.scrollTickInterval * Self.settleCoastDuration
    let threshold = TimeSnapper.slowReleaseThreshold
    let coast = min(max(projectedCoast, -threshold), threshold)

    let snapper = TimeSnapper(currentDate: timeManager.currentDate)
    let settledDate = snapper.settledTime(for: date.addingTimeInterval(coast), releasedAt: date)

    if settledDate == timeManager.currentDate {
      timeManager.switchToCurrent()
    } else {
      timeManager.setFixedTime(settledDate)
    }
  }

  private func stopContinuousScrolling() {
    scrollCancellable?.cancel()
    scrollCancellable = nil
    scrubbedHour = nil
    lastHourTickAt = nil
    isPastCurrentTime = nil
  }

  private func centerRocker() {
    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
      rockerOffset = 0
    }
  }
}

#Preview {
  TimeRockerControl()
    .environment(TimeManager())
    .frame(width: 350)
}
