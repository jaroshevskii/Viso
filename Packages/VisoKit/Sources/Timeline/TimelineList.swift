import DesignSystem
import PhotoViews
import SwiftUI

/// The timeline of a narrow window: a row for each photo, with all dates on one shared axis.
package struct TimelineList: View {
  private let items: [TimelineItem]
  private let select: (TimelineItem.ID) -> Void

  package init(_ items: [TimelineItem], select: @escaping (TimelineItem.ID) -> Void) {
    self.items = items
    self.select = select
  }

  package var body: some View {
    let axis = TimelineAxis(items.flatMap { $0.marks.map(\.date) })
    LazyVStack(spacing: 0) {
      ForEach(items) { item in
        Button {
          select(item.id)
        } label: {
          Row(item: item, axis: axis)
        }
        .buttonStyle(.plain)
        .timelineAccessibility(item, isSelected: false)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.separator).frame(height: 1) }
      }
    }
  }
}

private struct Row: View {
  let item: TimelineItem
  let axis: TimelineAxis
  @ScaledMetric private var photoSize = 58.0

  var body: some View {
    HStack(spacing: 14) {
      PhotoView(item.photo)
        .frame(width: min(photoSize, 90), height: min(photoSize, 90))
        .clipShape(.rect(cornerRadius: 3))
      VStack(alignment: .leading, spacing: 4) {
        Text(item.title).font(.body.weight(.medium)).foregroundStyle(Palette.text)
        Text(item.isOpen ? item.comparison.text : item.dateText)
          .font(.subheadline)
          .foregroundStyle(item.isOpen ? Palette.selection : Palette.secondaryText)
        GeometryReader { geometry in
          ZStack(alignment: .leading) {
            Rectangle().fill(Palette.separator).frame(height: 1)
            ForEach(item.marks, id: \.self) { mark in
              DateBand(mark: mark, axis: axis, width: geometry.size.width, height: 8)
            }
          }
          .frame(maxHeight: .infinity)
        }
        .frame(height: 10)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(.vertical, 12)
    .contentShape(.rect)
  }
}
