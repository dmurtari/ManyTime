//
//  IOSSettingsView.swift
//  ManyTime
//
//  Created by Domenic Murtari on 2026/11/08.
//

import SwiftUI

#if os(iOS)
struct IOSSettingsView: View {
  @StateObject private var preferences = AppPreferences.shared
  @EnvironmentObject private var timeZoneManager: TimeZoneManager

  @State private var selectedPresetFormat: String = ""

  private let presetFormats: [String] = ["hh:mm a", "HH:mm"]

  var body: some View {
    Form {
      Section {
        Picker("Format", selection: $selectedPresetFormat) {
          Text("1:23 PM").tag(presetFormats[0])
          Text("13:23").tag(presetFormats[1])
          Text("Custom").tag("")
        }
        .onChange(of: selectedPresetFormat) { _, newValue in
          if !newValue.isEmpty {
            preferences.dropdownTimeFormat = newValue
          }
        }

        if selectedPresetFormat.isEmpty {
          LabeledContent("Custom Format") {
            TextField("Format", text: $preferences.dropdownTimeFormat)
              .multilineTextAlignment(.trailing)
              .textInputAutocapitalization(.never)
              .autocorrectionDisabled()
          }
        }
      } footer: {
        Text("The time format to use for each time zone in the list")
      }

      Section {
        Toggle("Show device time zone", isOn: Binding(
          get: { preferences.showDeviceTimeZone },
          set: { timeZoneManager.setDeviceTimeZoneVisible($0) }
        ))
      } footer: {
        Text("Add the device’s current time zone to the list.")
      }

      Section {
        Toggle("Rocker Control", isOn: $preferences.showRockerControls)
        Toggle("Step Arrows", isOn: $preferences.showStepArrows)
        Toggle("Time Offset", isOn: $preferences.showTimeOffset)
      } header: {
        Text("Time Controls")
      } footer: {
        Text("Rocker scrolls continuously. Arrows move in 5 minute steps. The offset shows how far the time is from the preset.")
      }

      Section {
        Toggle("Haptic Feedback", isOn: $preferences.hapticFeedbackOnScroll)
      } footer: {
        Text("Use haptic feedback when interacting with the time.")
      }

      Section {
        LabeledContent("Version", value: version)
      } header: {
        Text("About")
      } footer: {
        DataAttributionText()
      }
    }
    .onAppear {
      if presetFormats.contains(preferences.dropdownTimeFormat) {
        selectedPresetFormat = preferences.dropdownTimeFormat
      }
    }
  }

  private var version: String {
    Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "N/A"
  }
}

#Preview {
  NavigationStack {
    IOSSettingsView()
      .navigationTitle("Settings")
      .navigationBarTitleDisplayMode(.inline)
      .environmentObject(TimeZoneManager())
  }
}
#endif
