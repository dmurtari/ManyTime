//
//  GeneralSettingsView.swift
//  ManyTime
//
//  Created by Domenic Murtari on 2/23/25.
//

import SwiftUI

struct GeneralSettingsView: View {
  @StateObject private var preferences = AppPreferences.shared

  @State private var selectedPresetFormat: String = ""

  private let presetFormats: [String] = ["hh:mm a", "HH:mm", "MM/dd hh:mm a", "MM/dd HH:mm"]

  var body: some View {
    VStack(spacing: 16) {
      VStack(alignment: .leading) {
        Text("Time Zone List")
          .font(.system(size: 14, weight: .bold))
        Divider()

        VStack(alignment: .leading, spacing: 8) {
          HStack {
            Picker("Format", selection: $selectedPresetFormat) {
              Text("1:23 PM").tag(presetFormats[0])
              Text("13:23").tag(presetFormats[1])
              Text("Custom").tag("")
            }
            .onChange(of: selectedPresetFormat) { _, newValue in
              if !selectedPresetFormat.isEmpty {
                preferences.dropdownTimeFormat = newValue
              }
            }

            if selectedPresetFormat.isEmpty {
              TextField("Format", text: $preferences.dropdownTimeFormat)
            }
          }

          Text("The time format shown in the time zone list (use `{name}` to include the time zone name)")
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .padding([.top], 6)

        VStack(alignment: .leading, spacing: 8) {
          Toggle("Show Time Bar", isOn: $preferences.showTimeBar)
          Text("Help compare times across timezones with a visual bar")
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .padding([.top], 6)

        if preferences.showTimeBar {
          VStack(alignment: .leading, spacing: 8) {
            Toggle("Scroll with Rocker Control", isOn: $preferences.showRockerControls)
            Text("Show a rocker control to scroll the time bar")
              .font(.callout)
              .foregroundStyle(.secondary)
          }
          .padding([.top], 6)

          VStack(alignment: .leading, spacing: 8) {
            Toggle("Step with Arrows", isOn: $preferences.showStepArrows)
            Text("Show arrows to move the time in 5 minute steps")
              .font(.callout)
              .foregroundStyle(.secondary)
          }
          .padding([.top], 6)
        }

        VStack(alignment: .leading, spacing: 8) {
          Toggle("Show Time Offset", isOn: $preferences.showTimeOffset)
          Text("Show how far the displayed time is from now, like +2h 15m, and click to reset")
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .padding([.top], 6)

        VStack(alignment: .leading, spacing: 8) {
          Toggle("Haptic Feedback", isOn: $preferences.hapticFeedbackOnScroll)
          Text("Haptic feedback when scrolling past each hour")
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .padding([.top], 6)
      }

      #if os(macOS)
        VStack(alignment: .leading) {
          Text("General")
            .font(.system(size: 14, weight: .bold))
          Divider()

          VStack(alignment: .leading, spacing: 8) {
            Toggle("Launch at login", isOn: $preferences.launchOnLogin)
            Text("Automatically start when you login to your Mac")
              .font(.callout)
              .foregroundStyle(.secondary)
          }
          .padding([.top], 6)
          .padding([.bottom], 12)
        }
      #endif

    }
    .onAppear {
      if presetFormats.contains(preferences.dropdownTimeFormat) {
        selectedPresetFormat = preferences.dropdownTimeFormat
      }
    }
  }
}

#Preview {
  GeneralSettingsView()
    .environment(TimeManager())
}
