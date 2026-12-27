import CoreLocation
import Foundation
import GeoToolbox

/// Bridges between the App Intents native `PlaceDescriptor` (GeoToolbox) type and
/// the CloudKit-safe primitives (name + coordinate) stored on `TodoItem`.
enum TodoPlace {
    /// The CloudKit-safe primitives a `PlaceDescriptor` decomposes into — the same
    /// three values `TodoItem` stores and `descriptor(name:latitude:longitude:)`
    /// reassembles.
    struct Components {
        let name: String?
        let latitude: Double?
        let longitude: Double?
    }

    /// Reconstructs a `PlaceDescriptor` from stored primitives, or `nil` if there
    /// is no usable location.
    static func descriptor(name: String?, latitude: Double?, longitude: Double?) -> PlaceDescriptor? {
        if let latitude, let longitude {
            return PlaceDescriptor(
                representations: [.coordinate(CLLocationCoordinate2D(latitude: latitude, longitude: longitude))],
                commonName: name
            )
        }
        // An empty address traps in `PlaceDescriptor.init`.
        if let name, !name.isEmpty {
            return PlaceDescriptor(representations: [.address(name)], commonName: name)
        }
        return nil
    }

    /// Decomposes a `PlaceDescriptor` into the primitives stored on the model.
    ///
    /// The app shows a place by its name alone, so one that arrives without a name falls
    /// back to its address, and a dropped pin to its coordinate.
    static func decompose(_ place: PlaceDescriptor) -> Components {
        let coordinate = place.coordinate
        return Components(
            name: singleLine(place.commonName)
                ?? singleLine(place.address)
                ?? coordinate.map { String(format: "%.5f, %.5f", $0.latitude, $0.longitude) },
            latitude: coordinate?.latitude,
            longitude: coordinate?.longitude
        )
    }

    /// Addresses can span lines, and the stored name is shown and edited on one.
    private static func singleLine(_ text: String?) -> String? {
        let joined = (text ?? "")
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return joined.isEmpty ? nil : joined
    }
}
