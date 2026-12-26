//
//  AppPreferences.swift
//  ManyTime
//
//  Created by Domenic Murtari on 2/16/25.
//

import SwiftUI
#if os(macOS)
import ServiceManagement
#endif

@MainActor class AppPreferences: ObservableObject {
  @AppStorage("menuBarTimeFormat") var menuBarTimeFormat: String = "HH:mm" {
    didSet {
      notifyTimeFormatChanged()
    }
  }

  @AppStorage("dropdownTimeFormat") var dropdownTimeFormat: String = "HH:mm" {
    didSet {
      notifyTimeFormatChanged()
    }
  }

  @AppStorage("menuResetEnabled") var menuResetEnabled = true

  @AppStorage("menuResetDelayMinutes") var menuResetDelayMinutes = 2

  @AppStorage("showTimeBar") var showTimeBar = true

  @AppStorage("showRockerControls") var showRockerControls = true

  @AppStorage("showStepArrows") var showStepArrows = false

  @AppStorage("showTimeOffset") var showTimeOffset = true

  #if os(iOS)
    @AppStorage("hapticFeedbackOnScroll") var hapticFeedbackOnScroll = true
  #else
    @AppStorage("hapticFeedbackOnScroll") var hapticFeedbackOnScroll = false
  #endif

  @AppStorage("showDeviceTimeZone") var showDeviceTimeZone = false

  @AppStorage("showNonDeviceTimezoneInMenuBar") var showNonDeviceTimezoneInMenuBar = true

  @AppStorage("launchOnLogin") var launchOnLogin = false {
    didSet {
#if os(macOS)
      if launchOnLogin == true {
        try? SMAppService.mainApp.register()
      } else {
        try? SMAppService.mainApp.unregister()
      }
#endif
    }
  }

  private func notifyTimeFormatChanged() {
    TimeFormatterService.shared.updateTimeFormat()
  }

  static let shared = AppPreferences()
}

