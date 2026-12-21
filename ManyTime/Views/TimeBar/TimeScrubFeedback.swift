//
//  TimeScrubFeedback.swift
//  ManyTime
//

import SwiftUI

/// Plays haptics while the displayed time is being scrubbed. Pass `nil` for both values when not
/// scrubbing so that starting and ending a scrub doesn't trigger feedback.
struct TimeScrubFeedback: ViewModifier {
  let hour: Date?
  let isPastCurrentTime: Bool?

  @StateObject private var preferences = AppPreferences.shared

  #if os(iOS)
    private static let hourFeedback: SensoryFeedback = .selection
    private static let currentTimeFeedback: SensoryFeedback = .impact(weight: .light)
  #else
    private static let hourFeedback: SensoryFeedback = .alignment
    private static let currentTimeFeedback: SensoryFeedback = .alignment
  #endif

  func body(content: Content) -> some View {
    content
      .sensoryFeedback(Self.currentTimeFeedback, trigger: isPastCurrentTime) { old, new in
        preferences.hapticFeedbackOnScroll && old != nil && new != nil
      }
      .sensoryFeedback(Self.hourFeedback, trigger: hour) { old, new in
        preferences.hapticFeedbackOnScroll && old != nil && new != nil
      }
  }
}

extension View {
  func timeScrubFeedback(hour: Date?, isPastCurrentTime: Bool?) -> some View {
    modifier(TimeScrubFeedback(hour: hour, isPastCurrentTime: isPastCurrentTime))
  }
}
