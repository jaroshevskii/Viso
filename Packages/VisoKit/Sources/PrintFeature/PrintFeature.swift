import ComposableArchitecture
import Foundation
import Persistence
import SQLiteData
import Timeline
import VisoCore

/// One photo, what people remember about it, and the date they settle on.
@Reducer
package struct PrintFeature: Sendable {
  @ObservableState
  package struct State: Equatable, Identifiable {
    package let printID: Print.ID
    @ObservationStateIgnored
    @Fetch package var details: PrintDetails?
    package var title = ""
    package var isRenaming = false
    @Presents package var newAccount: AccountForm.State?
    @Presents package var alert: AlertState<Action.Alert>?

    package var id: Print.ID { printID }

    package init(printID: Print.ID) {
      self.printID = printID
      _details = Fetch(
        wrappedValue: nil, PrintDetailsRequest(printID: printID), animation: .default)
    }
  }

  package enum Action: BindableAction {
    case addMemoryTapped
    case alert(PresentationAction<Alert>)
    case binding(BindingAction<State>)
    case deleteAccountTapped(Account)
    case deletePhotoTapped
    case editOutlineTapped
    case failed(String)
    case newAccount(PresentationAction<AccountForm.Action>)
    case renameConfirmed
    case renameTapped
    /// `nil` leaves the date open again.
    case settleTapped(Account.ID?)
    case delegate(Delegate)

    @CasePathable
    package enum Alert: Equatable {
      case confirmDeleteAccount(Account.ID)
      case confirmDeletePhoto
    }

    @CasePathable
    package enum Delegate: Equatable {
      case deleted
      case editOutline(Print.ID)
    }
  }

  @Dependency(\.date.now) private var now
  @Dependency(\.defaultDatabase) private var database
  @Dependency(\.uuid) private var uuid

  package init() {}

  package var body: some ReducerOf<Self> {
    BindingReducer()
    Reduce { state, action in
      let id = state.printID
      switch action {
      case .addMemoryTapped:
        state.newAccount = AccountForm.State()
        return .none

      case .alert(.presented(.confirmDeleteAccount(let accountID))):
        return write { db in try Account.find(accountID).delete().execute(db) }

      case .alert(.presented(.confirmDeletePhoto)):
        return .run { send in
          try await database.write { db in try Print.find(id).delete().execute(db) }
          await send(.delegate(.deleted))
        } catch: { error, send in
          await send(.failed(error.localizedDescription))
        }

      case .deleteAccountTapped(let account):
        state.alert = .confirmDelete(account)
        return .none

      case .deletePhotoTapped:
        state.alert = .confirmDeletePhoto
        return .none

      case .editOutlineTapped:
        return .send(.delegate(.editOutline(id)))

      case .failed(let message):
        state.alert = AlertState {
          TextState("The change wasn't saved")
        } message: {
          TextState(message)
        }
        return .none

      case .newAccount(.presented(.delegate(.save(let entry)))):
        state.newAccount = nil
        let account = Account(
          id: uuid(), printID: id, author: entry.author, relation: entry.relation,
          statement: entry.statement, date: entry.date, createdAt: now)
        return write { db in try Account.insert { account }.execute(db) }

      case .renameConfirmed:
        let title = state.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return write { db in
          try Print.find(id).update { $0.title = #bind(title) }.execute(db)
        }

      case .renameTapped:
        state.title = state.details?.print.title ?? ""
        state.isRenaming = true
        return .none

      case .settleTapped(let accountID):
        return write { db in
          try Print.find(id).update { $0.settledAccountID = #bind(accountID) }.execute(db)
        }

      case .alert, .binding, .delegate, .newAccount:
        return .none
      }
    }
    .ifLet(\.$newAccount, action: \.newAccount) { AccountForm() }
    .ifLet(\.$alert, action: \.alert)
  }

  private func write(_ change: @escaping @Sendable (Database) throws -> Void) -> Effect<Action> {
    .run { _ in
      try await database.write { db in try change(db) }
    } catch: { error, send in
      await send(.failed(error.localizedDescription))
    }
  }
}

extension AlertState where Action == PrintFeature.Action.Alert {
  static func confirmDelete(_ account: Account) -> Self {
    AlertState {
      TextState("Delete what \(account.author) said?")
    } actions: {
      ButtonState(role: .destructive, action: .confirmDeleteAccount(account.id)) {
        TextState("Delete")
      }
      ButtonState(role: .cancel) { TextState("Keep") }
    }
  }

  static var confirmDeletePhoto: Self {
    AlertState {
      TextState("Remove this photo?")
    } actions: {
      ButtonState(role: .destructive, action: .confirmDeletePhoto) { TextState("Remove") }
      ButtonState(role: .cancel) { TextState("Keep") }
    } message: {
      TextState("Its outline and memories will be deleted. The album page stays as it is.")
    }
  }
}

/// Everything one photo's screen shows.
package struct PrintDetails: Equatable, Sendable {
  package var print: Print
  package var page: Page
  package var accounts: [Account]

  package var timelineItem: TimelineItem {
    TimelineItem(print: print, page: page, accounts: accounts)
  }
}

package struct PrintDetailsRequest: FetchKeyRequest {
  let printID: Print.ID

  package func fetch(_ db: Database) throws -> PrintDetails? {
    guard
      let print = try Print.find(printID).fetchOne(db),
      let page = try Page.find(print.pageID).fetchOne(db)
    else { return nil }
    return PrintDetails(
      print: print, page: page,
      accounts: try Account.where { $0.printID.eq(printID) }.order(by: \.createdAt).fetchAll(db))
  }
}
