//
//  TimeView.swift
//  SharedMoment
//
//  Created by Domenic Murtari on 1/31/25.
//

import SwiftUI

struct TimeView: View {
  @Environment(TimeManager.self) private var timeManager
  @EnvironmentObject private var timeZoneManager: TimeZoneManager

  @StateObject private var preferences = AppPreferences.shared

  @State private var editableDisplayName: String = ""
  @FocusState private var isDisplayNameFocused: Bool
  @Binding var isEditing: Bool

  var timeZone: TimeZoneItem
  var index: Int

  init(
    isEditing: Binding<Bool> = .constant(false),
    timeZone: TimeZoneItem,
    index: Int = 0
  ) {
    self._isEditing = isEditing
    self.timeZone = timeZone
    self.index = index
  }

  var displayDate: Date { timeManager.displayDate }

  var offset: String {
    let offsetInHours = timeZone.timeZoneObject.secondsFromGMT() / 3600
    let formattedOffset =
      offsetInHours > 0
      ? "GMT+\(offsetInHours)"
      : "GMT-\(abs(offsetInHours))"

    return formattedOffset
  }

  var readableDate: AttributedString {
    Self.readableDate(for: displayDate, in: timeZone.timeZoneObject, now: timeManager.currentDate)
  }

  static let differentDayColor = Color.indigo

  static func readableDate(
    for date: Date,
    in timeZone: TimeZone,
    now: Date,
    deviceTimeZone: TimeZone = .current
  ) -> AttributedString {
    var format = Date.FormatStyle()
      .weekday(.abbreviated)
      .month()
      .day()

    format.timeZone = timeZone

    var result = format.attributedStyle.format(date)
    let dayOffset = dayOffset(for: date, in: timeZone, now: now, deviceTimeZone: deviceTimeZone)
    guard dayOffset != 0 else { return result }

    for run in result.runs where run.foundation.dateField == .weekday {
      result[run.range].foregroundColor = differentDayColor
      result[run.range].inlinePresentationIntent = .stronglyEmphasized
    }

    var marker = AttributedString(dayOffset > 0 ? "+\(dayOffset)" : "−\(abs(dayOffset))")
    marker.foregroundColor = differentDayColor
    marker.inlinePresentationIntent = .stronglyEmphasized
    return marker + AttributedString(" · ") + result
  }

  static func dayOffset(
    for date: Date,
    in timeZone: TimeZone,
    now: Date,
    deviceTimeZone: TimeZone = .current
  ) -> Int {
    var calendar = Calendar.current
    calendar.timeZone = timeZone
    let rowDay = calendar.dateComponents([.year, .month, .day], from: date)
    calendar.timeZone = deviceTimeZone
    let deviceDay = calendar.dateComponents([.year, .month, .day], from: now)

    guard let rowStart = calendar.date(from: rowDay),
      let deviceStart = calendar.date(from: deviceDay)
    else { return 0 }

    return calendar.dateComponents([.day], from: deviceStart, to: rowStart).day ?? 0
  }

  var readableTimeZone: String {
    return timeZone
      .timeZoneObject
      .identifier
      .replacingOccurrences(of: "_", with: " ")
  }

  var body: some View {
    #if os(macOS)
      VStack {
        headerView

        if preferences.showTimeBar {
          TimeBarView(
            timeZone: .constant(timeZone.timeZoneObject),
            currentTime: Binding(
              get: { displayDate },
              set: {
                timeManager.setFixedTime($0)
              }
            ),
            positionInList: index
          )
        }
      }
      .onChange(of: isEditing) { _, newValue in
        if newValue {
          DispatchQueue.main.async { isDisplayNameFocused = true }
          editableDisplayName = timeZone.normalizedDisplayName
        } else {
          isDisplayNameFocused = false
        }
      }
    #else
      ZStack(alignment: .bottom) {
        if preferences.showTimeBar {
          TimeBarView(
            timeZone: .constant(timeZone.timeZoneObject),
            currentTime: Binding(
              get: { displayDate },
              set: {
                timeManager.setFixedTime($0)
              }
            ),
            positionInList: index
          )
          .allowsHitTesting(!isEditing)
        }

        VStack(spacing: 8) {
          headerView

          if preferences.showTimeBar {
            Color.clear
              .frame(height: Constants.TimeBarConstants.timeViewSide)
          }
        }
        .allowsHitTesting(!preferences.showTimeBar || isEditing)
      }
      .onChange(of: isEditing) { _, newValue in
        if newValue {
          DispatchQueue.main.async { isDisplayNameFocused = true }
          editableDisplayName = timeZone.normalizedDisplayName
        } else {
          isDisplayNameFocused = false
        }
      }
    #endif
  }

  @ViewBuilder
  private var headerView: some View {
    HStack {
      VStack(alignment: .leading) {
        if !isEditing {
          Text("\(timeZone.normalizedDisplayName)")
            .font(.system(size: 20))
            .fontWeight(.semibold)
        } else {
          HStack {
            #if os(macOS)
              TextField("Display Name", text: $editableDisplayName)
                .textFieldStyle(.roundedBorder)
                .focused($isDisplayNameFocused)
                .onExitCommand(perform: handleDisplayNameBlur)
                .onSubmit {
                  handleDisplayNameSave()
                }
            #else
              TextField("Display Name", text: $editableDisplayName)
                .textFieldStyle(.roundedBorder)
                .focused($isDisplayNameFocused)
                .onSubmit {
                  handleDisplayNameSave()
                }
            #endif

            Button("Cancel", systemImage: "x.circle") {
              handleDisplayNameBlur()
            }
            .buttonStyle(.glass)
            .labelStyle(.iconOnly)

            Button("Save", systemImage: "checkmark") {
              handleDisplayNameSave()
            }
            .buttonStyle(.glassProminent)
            .labelStyle(.iconOnly)
          }
        }

        if timeZone.displayName != nil {
          Text("\(offset) (\(readableTimeZone))")
            .font(.system(size: 14))
            .foregroundStyle(.secondary)
        } else {
          Text("\(offset)")
            .font(.system(size: 14))
            .foregroundStyle(.secondary)
        }
      }

      Spacer()

      VStack(alignment: .trailing) {
        HStack {
          Text(
            TimeFormatterService.shared.dropdownTimeFormat(
              from: displayDate,
              timeZone: timeZone
            )
          )
          .font(.system(size: 20))
          .fontWeight(.semibold)
          .monospacedDigit()
        }

        Text(readableDate)
          .font(.system(size: 14))
          .foregroundStyle(.secondary)
      }
    }
  }

  func handleDisplayNameEdit() {
    isEditing = true
    editableDisplayName = timeZone.normalizedDisplayName
  }

  func handleDisplayNameSave() {
    Task {
      timeZoneManager.updateDisplayName(
        for: timeZone.id,
        newName: editableDisplayName
      )
      isEditing = false
      editableDisplayName = ""
    }
  }

  func handleDisplayNameBlur() {
    isEditing = false
    isDisplayNameFocused = false
  }
}

#Preview("Local") {
  TimeView(
    isEditing: .constant(false),
    timeZone: TimeZoneItem(timeZone: TimeZone.current, displayName: "Current"),
  )
  .environment(TimeManager())
  .environment(TimeViewPosition())
  .environmentObject(TimeZoneManager())
}

#Preview("Los Angeles") {
  TimeView(
    isEditing: .constant(false),
    timeZone: TimeZoneItem(
      timeZone: TimeZone(identifier: "America/Los_Angeles")!,
      displayName: nil
    ),
  )
  .environment(TimeManager())
  .environment(TimeViewPosition())
  .environmentObject(TimeZoneManager())
}
