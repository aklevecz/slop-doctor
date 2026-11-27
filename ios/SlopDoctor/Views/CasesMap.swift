import MapKit
import SwiftUI

/// Every shown case as a status shape on the map (src/lib/components/SlopMap.svelte).
/// Tapping a pin selects its case; the card at the bottom opens it.
struct CasesMap: View {
    let cases: [SlopCase]
    @Binding var selectedID: Int?
    @Binding var position: MapCameraPosition
    let imageURL: (String?) -> URL?

    private var selected: SlopCase? {
        guard let selectedID else { return nil }
        return cases.first { $0.id == selectedID }
    }

    var body: some View {
        Map(position: $position) {
            ForEach(cases) { record in
                Annotation(record.title, coordinate: record.coordinate, anchor: .center) {
                    PinButton(record: record, active: record.id == selectedID) {
                        withAnimation(.snappy) { selectedID = record.id }
                    }
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(emphasis: .muted, pointsOfInterest: .excludingAll))
        .overlay(alignment: .bottom) {
            if let selected {
                SelectedCaseCard(
                    record: selected,
                    imageURL: imageURL(selected.beforeURL),
                    close: { withAnimation(.snappy) { selectedID = nil } }
                )
                .padding(12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .accessibilityLabel("Map of cases")
    }
}

private struct PinButton: View {
    let record: SlopCase
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            StatusMark(status: record.status, size: active ? 28 : 22)
                .shadow(color: Theme.ink, radius: 0, x: 2, y: 2)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(Format.caseNo(record.id)) \(record.title), \(record.status.label)")
        .accessibilityHint("Selects this case")
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier("pin.\(record.id)")
    }
}

/// The selected pin's case, like the web's map popup.
private struct SelectedCaseCard: View {
    let record: SlopCase
    let imageURL: URL?
    let close: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            RemoteImage(url: imageURL)
                .frame(width: 56, height: 56)
                .inkBorder()
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: "\(Format.caseNo(record.id)) \(record.title)")
                    .sectionHeading()
                    .lineLimit(2)
                StatusBadge(status: record.status)
            }
            Spacer(minLength: 0)
            NavigationLink(value: record.id) {
                Text("Open")
            }
            .buttonStyle(.ink)
            .accessibilityLabel("Open case \(Format.caseNo(record.id))")
            .accessibilityIdentifier("map.open")
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .foregroundStyle(Theme.ink)
        .padding(10)
        .background(Theme.background)
        .inkBorder()
        .background(Theme.ink.offset(x: 4, y: 4))
    }
}
