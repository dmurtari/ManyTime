import Foundation
import SwiftUI
import Testing

@testable import ManyTime

struct TimeViewPositionTests {
  private let fixed = TimeMode.fixed(Date(timeIntervalSince1970: 1000))

  @Test func interactingClaimsScrolling() {
    let position = TimeViewPosition()
    position.indexScrolledByUser = 1

    position.handleScrollPhase(.interacting, at: 2, timeMode: .current)
    #expect(position.indexScrolledByUser == 2)
  }

  @Test(arguments: [ScrollPhase.idle, .tracking, .animating])
  func otherPhasesReleaseOnlyTheirOwnRow(phase: ScrollPhase) {
    let position = TimeViewPosition()
    position.indexScrolledByUser = 1

    position.handleScrollPhase(phase, at: 2, timeMode: fixed)
    #expect(position.indexScrolledByUser == 1)

    position.handleScrollPhase(phase, at: 1, timeMode: fixed)
    #expect(position.indexScrolledByUser == nil)
  }

  @Test func deceleratingReleasesInCurrentMode() {
    let position = TimeViewPosition()
    position.indexScrolledByUser = 1

    position.handleScrollPhase(.decelerating, at: 2, timeMode: .current)
    #expect(position.indexScrolledByUser == nil)
  }

  @Test func deceleratingKeepsScrollingInFixedMode() {
    let position = TimeViewPosition()
    position.indexScrolledByUser = 1

    position.handleScrollPhase(.decelerating, at: 1, timeMode: fixed)
    #expect(position.indexScrolledByUser == 1)
  }
}
