import DesignSystem
import PhotoViews
import SwiftUI

/// The timeline of a wide window: photos in question on their own rows, then everything dated.
package struct TimelineTrack: View {
  private let items: [TimelineItem]
  private let selection: TimelineItem.ID?
  private let select: (TimelineItem.ID) -> Void
  @ScaledMetric(relativeTo: .caption) private var rowHeight = 40.0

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
    GeometryReader { geometry in
      let width = geometry.size.width
      let lanes = TimelineLanes(
        items.filter { !$0.isOpen }, axis: axis, width: width, minimumWidth: rowHeight)
      VStack(alignment: .leading, spacing: 0) {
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
            if !undated.isEmpty {
              UndatedRow(
                items: undated, height: rowHeight - 4, selection: selection, select: select)
            }
          }
        }
        .scrollBounceBehavior(.basedOnSize)
      }
      .background(alignment: .topLeading) { YearLines(axis: axis) }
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

  var body: some View {
    Button(action: action) {
      ZStack(alignment: .topLeading) {
        // The name sits where no date is: before the first band.
        ForEach(Array(item.marks.enumerated()), id: \.offset) { index, mark in
          let end = axis.span(of: mark.date).upperBound * width
          DateBand(mark: mark, axis: axis, width: width, height: height - 10)
          Text("\(item.title), \(mark.author ?? ""): \(mark.date.text)")
            .font(.caption.weight(isSelected ? .semibold : .regular))
            .foregroundStyle(isSelected ? Palette.selection : Palette.text)
            .lineLimit(1)
            .frame(maxWidth: room(after: index, end: end), alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: height - 10)
            .offset(x: end + 6)
        }
      }
      .frame(width: width, height: height, alignment: .leading)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .timelineAccessibility(item, isSelected: isSelected)
  }

  /// The space between a band and the next one to its right.
  private func room(after index: Int, end: Double) -> Double {
    let next = item.marks.map { axis.span(of: $0.date).lowerBound * width }.filter { $0 > end }
      .min()
    return max(0, (next ?? width) - end - 12)
  }
}

private struct ClipView: View {
  let clip: TimelineLanes.Clip
  let height: Double
  let isSelected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        PhotoView(clip.item.photo).frame(width: height, height: height).clipped()
        if clip.width > height * 2 {
          Text(clip.item.title).font(.caption).lineLimit(1).foregroundStyle(Palette.text)
        }
      }
      .frame(width: clip.width - 2, height: height, alignment: .leading)
      .background(Palette.clip)
      .clipShape(.rect(cornerRadius: 3))
      .overlay {
        if isSelected {
          RoundedRectangle(cornerRadius: 3).strokeBorder(Palette.selection, lineWidth: 2)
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
      .accessibilityValue(item.dateText)
      .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
  }
}
