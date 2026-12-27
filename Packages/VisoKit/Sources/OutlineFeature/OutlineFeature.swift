import ComposableArchitecture
import CoreGraphics
import Foundation
import Persistence
import SQLiteData
import VisoCore

private struct PhotoRemoved: LocalizedError {
  var errorDescription: String? { "The photo has been removed." }
}

/// Adds a photo the scanner missed, or moves the corners of one it found.
@Reducer
package struct OutlineFeature: Sendable {
  @ObservableState
  package struct State: Equatable {
    package let page: Page
    /// `nil` for a photo that isn't stored yet.
    package let printID: Print.ID?
    package var outline: Quad
    /// The part of the page on screen. It stays put while a corner moves.
    package var region: CGRect
    @Presents package var alert: AlertState<Never>?

    /// Starts with an outline in the middle of the page.
    package init(addingTo page: Page) {
      self.page = page
      printID = nil
      outline = Quad(x: 0.3, y: 0.3, width: 0.4, height: 0.4)
      region = CGRect(x: 0, y: 0, width: 1, height: 1)
    }

    package init(editing print: Print, on page: Page) {
      self.page = page
      printID = print.id
      outline = print.outline
      region = Self.region(around: print.outline)
    }

    /// The outline with a margin, so a corner has room to move.
    static func region(around outline: Quad) -> CGRect {
      let (x, y) = (outline.corners.map(\.x), outline.corners.map(\.y))
      return CGRect(
        x: x.min()!, y: y.min()!, width: x.max()! - x.min()!, height: y.max()! - y.min()!
      ).insetBy(dx: -0.06, dy: -0.06)
    }
  }

  package enum Action {
    case alert(PresentationAction<Never>)
    case cancelTapped
    case cornerMoved(Quad.Corner, to: Quad.Point)
    case cornerReleased
    case failed(String)
    case saveTapped
    case delegate(Delegate)

    @CasePathable
    package enum Delegate: Equatable {
      case saved(Print.ID)
    }
  }

  @Dependency(\.defaultDatabase) private var database
  @Dependency(\.dismiss) private var dismiss
  @Dependency(\.uuid) private var uuid

  package init() {}

  package var body: some ReducerOf<Self> {
    Reduce { state, action in
      switch action {
      case .cancelTapped:
        return .run { _ in await dismiss() }

      case .cornerMoved(let corner, let point):
        let onPage = Quad.Point(x: min(1, max(0, point.x)), y: min(1, max(0, point.y)))
        // A corner that would fold the outline stays where it was.
        state.outline = state.outline.moving(corner, to: onPage) ?? state.outline
        return .none

      case .cornerReleased:
        // A print that was found only in part needs room to grow past the old margin.
        if state.printID != nil { state.region = State.region(around: state.outline) }
        return .none

      case .failed(let message):
        state.alert = AlertState {
          TextState("The outline wasn't saved")
        } message: {
          TextState(message)
        }
        return .none

      case .saveTapped:
        let id = state.printID ?? uuid()
        return .run {
          [isNew = state.printID == nil, page = state.page, outline = state.outline] send in
          try await database.write { db in
            if isNew {
              let last =
                try Print.where { $0.pageID.eq(page.id) }
                .select { $0.position.max() }.fetchOne(db) ?? nil
              let position = last.map { $0 + 1 } ?? 0
              try Print.insert {
                Print(id: id, pageID: page.id, position: position, outline: outline)
              }.execute(db)
            } else {
              try Print.find(id).update {
                $0.outline = #bind(outline, as: Quad.JSONRepresentation.self)
              }.execute(db)
              guard db.changesCount == 1 else { throw PhotoRemoved() }
            }
          }
          await send(.delegate(.saved(id)))
        } catch: { error, send in
          await send(.failed(error.localizedDescription))
        }

      case .alert, .delegate:
        return .none
      }
    }
    .ifLet(\.$alert, action: \.alert)
  }
}
