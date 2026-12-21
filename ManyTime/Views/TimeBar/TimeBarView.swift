//
//  TimeBarView.swift
//  ManyTime
//
//  Created by Domenic Murtari on 2025/11/01.
//

import OSLog
import SwiftUI

struct TimeBarView: View {
  @Environment(TimeManager.self) private var timeManager
  @Environment(TimeViewPosition.self) private var timeViewPosition: TimeViewPosition

  @Binding var timeZone: TimeZone
  @Binding var currentTime: Date
  var positionInList: Int

  @State private var timeline = TimeBarTimeline()
  @State private var snapState = TimeSnapState()
  @State private var viewWidth: CGFloat = Constants.AppViewConstants.timeMenuWidth
  @State private var scrolledHour: Date?
  @State private var isPastCurrentTime: Bool?
  @State private var lastScrollTime: Date?

  @StateObject private var preferences = AppPreferences.shared

  private let logger = Logger(subsystem: "com.dmurtari.ManyTime", category: "TimeBarView")

  var body: some View {
    @Bindable var timeViewPosition = timeViewPosition

    ScrollView([.horizontal]) {
      #if os(iOS)
        VStack(spacing: 0) {
          Spacer(minLength: 0)
          LazyHStack(spacing: 0) {
            ForEach(timeline.dates, id: \.self) { date in
              let hourValue = timeline.hour(of: date)

              TimeBarTimeView(
                date: .constant(date),
                dimension: Int(Constants.TimeBarConstants.timeViewSide),
                timeZone: timeZone,
                hour: hourValue,
                showDate: hourValue == 0
              )
              .clipShape(
                UnevenRoundedRectangle(
                  cornerRadii: .init(
                    topLeading: hourValue == 0 ? 6 : 0,
                    bottomLeading: hourValue == 0 ? 6 : 0,
                    bottomTrailing: hourValue == 23 ? 6 : 0,
                    topTrailing: hourValue == 23 ? 6 : 0
                  )
                )
              )
            }
          }
          .frame(height: Constants.TimeBarConstants.timeViewSide)
        }
      #else
        LazyHStack(spacing: 0) {
          ForEach(timeline.dates, id: \.self) { date in
            let hourValue = timeline.hour(of: date)

            TimeBarTimeView(
              date: .constant(date),
              dimension: Int(Constants.TimeBarConstants.timeViewSide),
              timeZone: timeZone,
              hour: hourValue,
              showDate: hourValue == 0
            )
            .clipShape(
              UnevenRoundedRectangle(
                cornerRadii: .init(
                  topLeading: hourValue == 0 ? 6 : 0,
                  bottomLeading: hourValue == 0 ? 6 : 0,
                  bottomTrailing: hourValue == 23 ? 6 : 0,
                  topTrailing: hourValue == 23 ? 6 : 0
                )
              )
            )
          }
        }
      #endif
    }
    .scrollPosition($timeViewPosition.scrollPositions[positionInList])
    .scrollTargetBehavior(TimeSnapBehavior(timeline: timeline, state: snapState))
    .onScrollGeometryChange(for: CGFloat.self) { geo in
      geo.contentOffset.x
    } action: { oldX, newX in
      guard oldX != newX else {
        return
      }

      snapState.offset = newX

      let scrollTime = timeline.time(atOffset: newX, viewWidth: viewWidth)

      switch timeline.edgeAction(forOffset: newX, viewWidth: viewWidth) {
      case .prepend:
        let addedWidth = timeline.prepend()
        timeViewPosition.scrollPositions[positionInList] = ScrollPosition(
          x: snapState.offset + addedWidth)
      case .append:
        timeline.append()
      case .none:
        break
      }

      guard timeViewPosition.indexScrolledByUser == positionInList, let scrollTime else {
        return
      }

      timeManager.setFixedTime(scrollTime)

      if let lastScrollTime, scrollTime != lastScrollTime {
        snapState.direction = scrollTime > lastScrollTime ? .later : .earlier
      }
      lastScrollTime = scrollTime

      scrolledHour = timeline.startOfHour(for: scrollTime)
      isPastCurrentTime = scrollTime >= timeManager.currentDate
    }
    .defaultScrollAnchor(.bottomLeading)
    .onScrollPhaseChange { _, newPhase in
      if case .idle = newPhase {
        scrolledHour = nil
        isPastCurrentTime = nil
        lastScrollTime = nil

        let settledOnCurrentTime = timeline.isAtCurrentTime(
          offset: snapState.offset, viewWidth: viewWidth, currentDate: timeManager.currentDate)

        if timeViewPosition.indexScrolledByUser == positionInList, settledOnCurrentTime {
          timeManager.switchToCurrent()
        }
      }
      timeViewPosition.handleScrollPhase(
        newPhase, at: positionInList, timeMode: timeManager.timeMode)
      snapState.isEnabled = timeViewPosition.indexScrolledByUser == positionInList
    }
    .scrollIndicators(preferences.showRockerControls ? .never : .hidden)
    #if os(macOS)
      .frame(height: Constants.TimeBarConstants.timeViewSide)
      .frame(width: Constants.AppViewConstants.timeMenuWidth)
    #else
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .contentShape(Rectangle())
    #endif
    .sensoryFeedback(.alignment, trigger: isPastCurrentTime) { old, new in
      guard preferences.hapticFeedbackOnScroll else { return false }
      return old != nil && new != nil
    }
    .sensoryFeedback(.alignment, trigger: scrolledHour) { old, new in
      guard preferences.hapticFeedbackOnScroll else { return false }
      return old != nil && new != nil
    }
    .onGeometryChange(for: CGFloat.self) { proxy in
      proxy.size.width
    } action: { newWidth in
      guard newWidth != viewWidth else { return }
      viewWidth = newWidth
      scrollToTime(timeManager.displayDate)
    }
    #if os(macOS)
      .overlay {
        Rectangle()
        .fill(.black)
        .frame(width: 2)
        .padding(.vertical, -1)
      }
    #else
      .overlay(alignment: .bottom) {
        Rectangle()
        .fill(.black)
        .frame(width: 2, height: Constants.TimeBarConstants.timeViewSide)
      }
    #endif
    .onAppear {
      logger.log("Starting onAppear Hook")

      guard timeline.dates.isEmpty else {
        scrollToTime(currentTime)
        logger.log("Date array not empty, scrolled to time")
        return
      }

      timeline.reset(around: currentTime, in: timeZone)

      Task { @MainActor in
        await Task.yield()
        scrollToTime(currentTime)
      }
    }
    .onChange(of: currentTime) { oldValue, newValue in
      guard timeViewPosition.indexScrolledByUser != positionInList else {
        return
      }

      let wasCurrent = if case .current = timeManager.timeMode { true } else { false }

      logger.log("currentTime changed from \(oldValue) to \(newValue)")
      scrollToTime(newValue)

      if wasCurrent {
        // Let scroll updates finish, then switch back to currentTime
        Task { @MainActor in
          await Task.yield()
          logger.log("Time mode is current, re-switching to current time")
          timeManager.switchToCurrent()
        }
      }
    }
    .onChange(of: timeManager.timeMode) { oldMode, newMode in
      guard case .current = newMode else { return }

      timeViewPosition.indexScrolledByUser = nil
      snapState.isEnabled = false

      logger.log("Switched to current time, resetting date array")
      timeline.reset(around: timeManager.displayDate, in: timeZone)

      Task { @MainActor in
        await Task.yield()
        scrollToTime(timeManager.displayDate)
      }
    }
    .onChange(of: timeZone) { _, newZone in
      timeline.reset(around: timeManager.displayDate, in: newZone)

      Task { @MainActor in
        await Task.yield()
        scrollToTime(timeManager.displayDate)
      }
    }
  }

  private func scrollToTime(_ time: Date) {
    guard let targetScrollX = timeline.scrollOffset(for: time, viewWidth: viewWidth) else {
      return
    }

    timeViewPosition.scrollPositions[positionInList] = ScrollPosition(x: targetScrollX)
  }
}

final class TimeSnapState {
  var offset: CGFloat = 0
  var direction: TimeSnapper.Direction = .later
  var isEnabled = false
  var containerWidth: CGFloat?
}

struct TimeSnapBehavior: ScrollTargetBehavior {
  let timeline: TimeBarTimeline
  let state: TimeSnapState

  func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
    let newWidth = context.containerSize.width
    defer { state.containerWidth = newWidth }

    if let oldWidth = state.containerWidth, oldWidth != newWidth {
      target.rect.origin.x = state.offset + (oldWidth - newWidth) / 2
      return
    }

    guard state.isEnabled else { return }

    target.rect.origin.x = timeline.snappedOffset(
      target.rect.minX,
      releasedAt: state.offset,
      direction: state.direction,
      viewWidth: context.containerSize.width,
      currentDate: .now
    )
  }
}

#Preview {
  TimeBarView(
    timeZone: .constant(TimeZone.current),
    currentTime: .constant(Date.now),
    positionInList: 0
  )
  .environment(TimeManager())
  .environment(TimeViewPosition())
}
