import MapKit
import SwiftUI

/// A map where a tap drops or moves the case's pin (src/lib/components/PinPicker.svelte).
struct PinPickerView: View {
    @Binding var pin: Pin?
    /// Bump to move the map to the pin after it was set from outside (photo, location).
    let focusRequest: Int

    @State private var position: MapCameraPosition

    init(pin: Binding<Pin?>, focusRequest: Int) {
        _pin = pin
        self.focusRequest = focusRequest
        _position = State(initialValue: pin.wrappedValue.map { Self.around($0) } ?? Self.world)
    }

    private static var world: MapCameraPosition {
        .region(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 20, longitude: 0),
            span: MKCoordinateSpan(latitudeDelta: 120, longitudeDelta: 180)
        ))
    }

    private static func around(_ pin: Pin) -> MapCameraPosition {
        .region(MKCoordinateRegion(center: pin.coordinate, latitudinalMeters: 500, longitudinalMeters: 500))
    }

    var body: some View {
        MapReader { proxy in
            Map(position: $position) {
                if let pin {
                    Annotation("Pin", coordinate: pin.coordinate, anchor: .center) {
                        StatusMark(status: .spotted, size: 22)
                            .shadow(color: Theme.ink, radius: 0, x: 2, y: 2)
                    }
                    .annotationTitles(.hidden)
                }
            }
            .mapStyle(.standard(emphasis: .muted, pointsOfInterest: .excludingAll))
            .onTapGesture(coordinateSpace: .local) { point in
                guard let coordinate = proxy.convert(point, from: .local) else { return }
                let tapped = Pin(latitude: coordinate.latitude, longitude: coordinate.longitude).rounded()
                if tapped.isValid { pin = tapped }
            }
        }
        .inkBorder()
        .onChange(of: pin) { old, new in
            // The first pin brings the map in close, as on the web.
            if old == nil, let new {
                withAnimation { position = Self.around(new) }
            }
        }
        .onChange(of: focusRequest) { _, _ in
            if let pin {
                withAnimation { position = Self.around(pin) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Map: tap to place the pin")
        .accessibilityValue(pin.map { Format.coordinates($0.latitude, $0.longitude) } ?? "No pin")
        .accessibilityIdentifier("form.map")
    }
}
