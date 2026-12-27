import DesignSystem
import PhotoViews
import SwiftUI

/// The timeline of a wide window: photos in question on their own rows, then everything dated.
package struct TimelineTrack: View {
  private let items: [TimelineItem]
  private let selection: TimelineItem.ID?
  private let select: (TimelineItem.ID) -> Void
  @ScaledMetric(relativeTo: .caption) private var rowHeight = 32.0

  package init(
    _ items: [TimelineItem], selection: TimelineItem.ID?,
    select: @escaping (TimelineItem.ID) -> Void
  ) {
    self.items = items
    self.selection = selection
    self.select = select
  }

  package var body: some View {
    let axis = TimelineAxis(items.flatMap { $0.marks.map(\.date) })
    let open = items.filter(\.isOpen)
    let undated = items.filter(\.marks.isEmpty)
    let hasDates = undated.count < items.count
    GeometryReader { geometry in
      let width = geometry.size.width
      let lanes = TimelineLanes(
        items.filter { !$0.isOpen }, axis: axis, width: width, minimumWidth: rowHeight)
      VStack(alignment: .leading, spacing: 0) {
        if hasDates {
          YearLabels(axis: axis, width: width).frame(height: 24, alignment: .top)
          ScrollView {
            VStack(alignment: .leading, spacing: 0) {
              ForEach(open) { item in
                OpenRow(
                  item: item, axis: axis, width: width, height: rowHeight,
                  isSelected: item.id == selection
                ) { select(item.id) }
              }
              ZStack(alignment: .topLeading) {
                ForEach(lanes.clips) { clip in
                  ClipView(clip: clip, height: rowHeight - 4, isSelected: clip.id == selection) {
                    select(clip.id)
                  }
                  .offset(x: clip.start, y: Double(clip.lane) * rowHeight)
                }
              }
              .frame(
                width: width, height: Double(lanes.count) * rowHeight, alignment: .topLeading)
            }
          }
          .scrollBounceBehavior(.basedOnSize)
        } else {
          // Years nobody named would look like an answer.
          Text(
            items.isEmpty
              ? "Photos you add to the page get their place in time here."
              : "Add what someone remembers about a photo, and it gets its place in time here."
          )
          .font(.subheadline)
          .foregroundStyle(Palette.secondaryText)
          .multilineTextAlignment(.center)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        if !undated.isEmpty {
          UndatedRow(items: undated, height: rowHeight - 4, selection: selection, select: select)
        }
      }
      .background(alignment: .topLeading) { if hasDates { YearLines(axis: axis) } }
    }
  }
}

private struct OpenRow: View {
  let item: TimelineItem
  let axis: TimelineAxis
  let width: Double
  let height: Double
  let isSelected: Bool
  let action: () -> Void
  @ScaledMetric(relativeTo: .caption) private var labelWidth = 120.0

  var body: some View {
    let lanes = MarkLanes(item.marks, axis: axis, width: width, labelWidth: labelWidth)
    Button(action: action) {
      ZStack(alignment: .topLeading) {
        ForEach(lanes.placements) { placement in
          DateBand(mark: placement.mark, width: placement.width, height: height - 10)
            .offset(x: placement.start)
            .overlay(alignment: .topLeading) { label(placement) }
            .offset(y: Double(placement.lane) * height)
        }
      }
      .frame(width: width, height: Double(lanes.count) * height, alignment: .topLeading)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .timelineAccessibility(item, isSelected: isSelected)
  }

  private func label(_ placement: MarkLanes.Placement) -> some View {
    let mark = placement.mark
    let isInside = placement.labelSide == .inside
    let color = isInside ? Palette.surround : isSelected ? Palette.selection : Palette.text
    let x =
      switch placement.labelSide {
      case .after: placement.end + 6
      case .before: placement.start - placement.labelWidth - 6
      case .inside: placement.start + 6
      }
    return Text("\(item.title), \(mark.author ?? ""): \(mark.date.text)")
      .font(.caption.weight(isSelected ? .semibold : .regular))
      .foregroundStyle(color)
      .lineLimit(1)
      .padding(.horizontal, isInside && !mark.date.isSure ? 4 : 0)
      .background(
        isInside && !mark.date.isSure ? AnyShapeStyle(Palette.text) : AnyShapeStyle(.clear)
      )
      .frame(
        width: placement.labelWidth, height: height - 10,
        alignment: placement.labelSide == .before ? .trailing : .leading
      )
      .offset(x: x)
  }
}

private struct ClipView: View {
  let clip: TimelineLanes.Clip
  let height: Double
  let isSelected: Bool
  let action: () -> Void

  private var isSure: Bool { clip.item.marks.allSatisfy(\.date.isSure) }

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        PhotoView(clip.item.photo).frame(width: height, height: height).clipped()
        if clip.width > height * 2 {
          Text(clip.item.title).font(.caption).lineLimit(1).foregroundStyle(Palette.text)
        }
      }
      .frame(width: clip.width - 2, height: height, alignment: .leading)
      .background(Palette.clip.opacity(isSure ? 1 : 0.5))
      .clipShape(.rect(cornerRadius: 3))
      .overlay {
        if isSelected {
          RoundedRectangle(cornerRadius: 3).strokeBorder(Palette.selection, lineWidth: 2)
        } else if !isSure {
          RoundedRectangle(cornerRadius: 3)
            .strokeBorder(
              Palette.secondaryText, style: StrokeStyle(lineWidth: 1.5, dash: DateBand.unsureDash))
        }
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .timelineAccessibility(clip.item, isSelected: isSelected)
  }
}

private struct UndatedRow: View {
  let items: [TimelineItem]
  let height: Double
  let selection: TimelineItem.ID?
  let select: (TimelineItem.ID) -> Void

  var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 6) {
        Text("No date").font(.caption).foregroundStyle(Palette.secondaryText)
        ForEach(items) { item in
          Button {
            select(item.id)
          } label: {
            PhotoView(item.photo).frame(width: height, height: height)
              .clipShape(.rect(cornerRadius: 3))
              .overlay {
                if item.id == selection {
                  RoundedRectangle(cornerRadius: 3).strokeBorder(Palette.selection, lineWidth: 2)
                }
              }
          }
          .buttonStyle(.plain)
          .timelineAccessibility(item, isSelected: item.id == selection)
        }
      }
      .padding(.horizontal, 6)
    }
    .frame(height: height + 8)
    .background(Palette.pane)
  }
}

extension View {
  func timelineAccessibility(_ item: TimelineItem, isSelected: Bool) -> some View {
    accessibilityElement(children: .ignore)
      .accessibilityLabel(item.title)
      .accessibilityValue(item.isOpen ? "\(item.comparison.text). \(item.dateText)" : item.dateText)
      .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
  }
}
