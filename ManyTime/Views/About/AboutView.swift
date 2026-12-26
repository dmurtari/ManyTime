//
//  AboutView.swift
//  ManyTime
//
//  Created by Domenic Murtari on 2026/08/05.
//

import SwiftUI

#if os(macOS)
  import AppKit
#else
  import UIKit
#endif

struct AboutView: View {
  var body: some View {
    VStack(spacing: 20) {
      #if os(macOS)
        Image(nsImage: appIcon)
          .resizable()
          .aspectRatio(contentMode: .fit)
          .frame(width: 128, height: 128)
      #else
        Image("AboutIcon")
          .resizable()
          .aspectRatio(contentMode: .fit)
          .frame(width: 128, height: 128)
          .clipShape(RoundedRectangle(cornerRadius: 128 * 0.2237, style: .continuous))
      #endif

      VStack(spacing: 4) {
        Text("Clockhopper")
          .font(.title2.bold())
        Text("Version \(version)")
          .font(.callout)
          .foregroundStyle(.secondary)
      }

      VStack(spacing: 4) {
        Text("Domenic Murtari")
        Link("gitlab.com/dmurtari/ManyTime", destination: repositoryURL!)
          .focusable(false)
      }
      .font(.callout)

      Divider()

      DataAttributionText()
        .font(.caption)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
    }
    .padding(24)
    .frame(width: 300)
    .fixedSize(horizontal: false, vertical: true)
  }

  #if os(macOS)
    private var appIcon: NSImage {
      NSApplication.shared.applicationIconImage
    }
  #endif

  private var version: String {
    Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "N/A"
  }

  private var buildNumber: String {
    Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "N/A"
  }

  private var repositoryURL: URL? {
    return URL(string: "https://gitlab.com/dmurtari/ManyTime")
  }
}

/// Required by the GeoNames CC BY 4.0 license.
struct DataAttributionText: View {
  var body: some View {
    Text(
      """
      Time zone and city data from [GeoNames](https://www.geonames.org), \
      used under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). \
      Filtered and reformatted for Clockhopper.
      """
    )
  }
}

#Preview {
  AboutView()
}
