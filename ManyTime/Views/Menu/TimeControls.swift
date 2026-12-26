//
//  TimeControls.swift
//  ManyTime
//

import SwiftUI

struct TimeStepButton: View {
  let later: Bool
  let side: CGFloat

  @Environment(TimeManager.self) private var timeManager
  @EnvironmentObject private var timeZoneManager: TimeZoneManager
  @StateObject private var preferences = AppPreferences.shared
  @State private var stepCount = 0

  var body: some View {
    Button { step() } label: { label }
      .buttonRepeatBehavior(.enabled)
      .disabled(timeZoneManager.displayedTimeZones.isEmpty)
      .sensoryFeedback(.selection, trigger: stepCount) { _, _ in
        preferences.hapticFeedbackOnScroll
      }
  }

  private var label: some View {
    Label(
      later ? "5 Minutes Later" : "5 Minutes Earlier",
      systemImage: later ? "chevron.right" : "chevron.left"
    )
    .labelStyle(.iconOnly)
    .fontWeight(.semibold)
    .frame(width: side, height: side)
    .contentShape(Rectangle())
  }

  private func step() {
    timeManager.stepTime(later: later)
    stepCount += 1
  }
}

struct TimeOffsetButton: View {
  let iconOnlyBackLabel: Bool
  let height: CGFloat
  let horizontalPadding: CGFloat
  let onReturn: () -> Void

  @Environment(TimeManager.self) private var timeManager
  @StateObject private var preferences = AppPreferences.shared
  @State private var returnCount = 0

  var body: some View {
    let minutes = timeManager.offsetMinutes

    Button {
      onReturn()
      timeManager.switchToCurrent()
      returnCount += 1
    } label: {
      label(minutes: minutes)
        .padding(.horizontal, horizontalPadding)
        .frame(minHeight: height)
        .contentShape(Rectangle())
    }
    .disabled(minutes == 0)
    .accessibilityLabel(minutes == 0 ? "Now" : "Back to Present")
    .accessibilityValue(TimeFormatterService.offsetDescription(minutes: minutes))
    #if os(iOS)
      .sensoryFeedback(.impact, trigger: returnCount) { _, _ in
        preferences.hapticFeedbackOnScroll
      }
    #endif
  }

  private func offsetContent(_ text: String, showsIcon: Bool) -> some View {
    HStack(spacing: 4) {
      if showsIcon {
        Image(systemName: "arrow.uturn.backward")
          .font(.caption.weight(.semibold))
      }
      Text(text)
        .monospacedDigit()
        .fontWeight(.medium)
    }
  }

  @ViewBuilder
  private func label(minutes: Int) -> some View {
    if preferences.showTimeOffset {
      offsetContent(TimeFormatterService.offsetDescription(minutes: 23 * 60 + 55), showsIcon: true)
        .hidden()
        .overlay {
          offsetContent(TimeFormatterService.offsetDescription(minutes: minutes), showsIcon: minutes != 0)
            .foregroundStyle(minutes == 0 ? .secondary : .primary)
            .frame(maxWidth: .infinity, alignment: minutes == 0 ? .center : .leading)
        }
    } else if iconOnlyBackLabel {
      Image(systemName: "arrow.uturn.backward")
        .help("Back to Present")
    } else {
      Label("Back to Present", systemImage: "arrow.uturn.backward")
    }
  }
}

struct TimeControlPill: View {
  var onReturn: () -> Void = {}

  @Environment(TimeManager.self) private var timeManager
  @StateObject private var preferences = AppPreferences.shared

  #if os(iOS)
    private static let side: CGFloat = 44
    private static let labelPadding: CGFloat = 16
  #else
    private static let side: CGFloat = 26
    private static let labelPadding: CGFloat = 10
  #endif

  private var showsArrows: Bool { preferences.showTimeBar && preferences.showStepArrows }

  private var showsLabel: Bool { preferences.showTimeOffset || timeManager.offsetMinutes != 0 }

  var body: some View {
    Group {
      if showsArrows || showsLabel {
        HStack(spacing: 0) {
          if showsArrows { TimeStepButton(later: false, side: Self.side) }

          if showsLabel {
            TimeOffsetButton(
              iconOnlyBackLabel: showsArrows,
              height: Self.side,
              horizontalPadding: showsArrows ? 4 : Self.labelPadding,
              onReturn: onReturn
            )
          }

          if showsArrows { TimeStepButton(later: true, side: Self.side) }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 4)
        .glassEffect(.regular.interactive(), in: .capsule)
        .fixedSize()
      }
    }
    .animation(.smooth, value: showsLabel)
  }
}

#Preview {
  TimeControlPill()
    .environment(TimeManager())
    .environmentObject(TimeZoneManager())
    .padding()
}
