import ComposableArchitecture
import DesignSystem
import SwiftUI
import VisoCore

/// Adds what one person remembers.
@Reducer
package struct AccountForm: Sendable {
  @ObservableState
  package struct State: Equatable {
    package var author = ""
    package var relation = ""
    package var statement = ""
    package var date = DateEntry()

    package init() {}

    /// The trimmed entry, or `nil` if something is missing.
    package var entry: Entry? {
      let author = author.trimmingCharacters(in: .whitespacesAndNewlines)
      let statement = statement.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !author.isEmpty, date.isValid, date.isKnown || !statement.isEmpty else { return nil }
      return Entry(
        author: author, relation: relation.trimmingCharacters(in: .whitespacesAndNewlines),
        statement: statement, date: date.date)
    }
  }

  package struct Entry: Equatable, Sendable {
    package let author: String
    package let relation: String
    package let statement: String
    package let date: HistoricalDate?
  }

  package enum Action: BindableAction {
    case binding(BindingAction<State>)
    case cancelTapped
    case saveTapped
    case delegate(Delegate)

    @CasePathable
    package enum Delegate: Equatable {
      case save(Entry)
    }
  }

  @Dependency(\.dismiss) private var dismiss

  package init() {}

  package var body: some ReducerOf<Self> {
    BindingReducer()
    Reduce { state, action in
      switch action {
      case .cancelTapped:
        return .run { _ in await dismiss() }
      case .saveTapped:
        guard let entry = state.entry else { return .none }
        return .send(.delegate(.save(entry)))
      case .binding, .delegate:
        return .none
      }
    }
  }
}

struct AccountFormView: View {
  @Bindable var store: StoreOf<AccountForm>
  @FocusState private var focus: Field?

  fileprivate enum Field { case author, year }

  var body: some View {
    NavigationStack {
      Form {
        Section("Who remembers") {
          TextField("Name", text: $store.author).focused($focus, equals: .author)
          TextField("Relation, such as granddaughter", text: $store.relation)
        }
        Section("What they said") {
          TextField("In their own words", text: $store.statement, axis: .vertical)
            .lineLimit(2...6)
        }
        DateSection(date: $store.date, focus: $focus)
      }
      .formStyle(.grouped)
      .navigationTitle("New memory")
      .inlineTitle()
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { store.send(.cancelTapped) }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save") { store.send(.saveTapped) }.disabled(store.entry == nil)
        }
      }
      .onAppear { focus = .author }
      // On iPad the keyboard covers the year, and Save would stay off for no visible reason.
      .onChange(of: store.date.isKnown) { focus = store.date.isKnown ? .year : nil }
    }
  }
}

private struct DateSection: View {
  @Binding var date: DateEntry
  let focus: FocusState<AccountFormView.Field?>.Binding

  var body: some View {
    Section {
      Toggle("They named a date", isOn: $date.isKnown).tint(Palette.selection)
      if date.isKnown {
        Picker("As precise as", selection: $date.precision) {
          ForEach(DateEntry.Precision.allCases, id: \.self) { precision in
            Text(precision.rawValue.capitalized).tag(precision)
          }
        }
        LabeledContent("Year") {
          // A number format would keep the old year until the field loses focus, and Save can be
          // tapped before that.
          TextField("Such as 1914", text: $date.yearText)
            .multilineTextAlignment(.trailing)
            .numberKeyboard()
            .focused(focus, equals: .year)
        }
        switch date.precision {
        case .decade, .year:
          EmptyView()
        case .season:
          Picker("Season", selection: $date.season) {
            ForEach(HistoricalDate.Season.allCases, id: \.self) { season in
              Text("\(season)".capitalized).tag(season)
            }
          }
        case .month:
          MonthPicker(month: $date.month)
        case .day:
          MonthPicker(month: $date.month)
          Picker("Day", selection: $date.day) {
            ForEach(1...31, id: \.self) { Text(verbatim: "\($0)").tag($0) }
          }
        }
        Toggle("Roughly", isOn: $date.isApproximate).tint(Palette.selection)
      }
    } header: {
      Text("When")
    } footer: {
      if date.isKnown {
        if let value = date.date {
          Text("Saved as: \(value.text)")
        } else {
          Text(date.year == nil ? "Enter the year." : "This date doesn't exist.")
        }
      }
    }
  }
}

extension DateEntry {
  var yearText: String {
    get { year.map(String.init) ?? "" }
    // Any script's digits count, because an Arabic keyboard types its own.
    set { year = Int(newValue.compactMap(\.wholeNumberValue).prefix(4).map(String.init).joined()) }
  }
}

private struct MonthPicker: View {
  @Binding var month: Int

  var body: some View {
    Picker("Month", selection: $month) {
      ForEach(1...12, id: \.self) { Text(CalendarDay.monthNames[$0 - 1]).tag($0) }
    }
  }
}

extension View {
  fileprivate func numberKeyboard() -> some View {
    #if os(iOS)
      keyboardType(.numberPad)
    #else
      self
    #endif
  }
}
