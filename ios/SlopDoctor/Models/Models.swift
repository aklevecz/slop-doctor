import CoreLocation
import Foundation

/// A case's place in its life: none of its attempts yet = spotted, some but none worked =
/// in treatment, one worked = cured. Unknown values from a newer server are kept as-is.
enum CaseStatus: Hashable, Sendable, Codable {
    case spotted
    case treating
    case cured
    case unknown(String)

    static let known: [CaseStatus] = [.spotted, .treating, .cured]

    init(rawValue: String) {
        switch rawValue {
        case "spotted": self = .spotted
        case "treating": self = .treating
        case "cured": self = .cured
        default: self = .unknown(rawValue)
        }
    }

    var rawValue: String {
        switch self {
        case .spotted: "spotted"
        case .treating: "treating"
        case .cured: "cured"
        case .unknown(let raw): raw
        }
    }

    /// Mirrors `statusLabel` in src/lib/meta.js.
    var label: String {
        switch self {
        case .spotted: "Spotted"
        case .treating: "In treatment"
        case .cured: "Cured"
        case .unknown(let raw): raw
        }
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.init(rawValue: try container.decode(String.self))
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// What kind of thing the slop is on. Mirrors `KINDS` in src/lib/meta.js.
enum CaseKind: Hashable, Sendable, Codable {
    case billboard
    case poster
    case signage
    case menu
    case packaging
    case mural
    case screen
    case other
    case unknown(String)

    static let known: [CaseKind] = [
        .billboard, .poster, .signage, .menu, .packaging, .mural, .screen, .other,
    ]

    init(rawValue: String) {
        switch rawValue {
        case "billboard": self = .billboard
        case "poster": self = .poster
        case "signage": self = .signage
        case "menu": self = .menu
        case "packaging": self = .packaging
        case "mural": self = .mural
        case "screen": self = .screen
        case "other": self = .other
        default: self = .unknown(rawValue)
        }
    }

    var rawValue: String {
        switch self {
        case .billboard: "billboard"
        case .poster: "poster"
        case .signage: "signage"
        case .menu: "menu"
        case .packaging: "packaging"
        case .mural: "mural"
        case .screen: "screen"
        case .other: "other"
        case .unknown(let raw): raw
        }
    }

    /// Mirrors `kindLabel`: anything unknown reads as "Other".
    var label: String {
        switch self {
        case .billboard: "Billboard"
        case .poster: "Poster or flyer"
        case .signage: "Storefront or signage"
        case .menu: "Menu"
        case .packaging: "Packaging"
        case .mural: "Mural or wrap"
        case .screen: "Screen or display"
        case .other, .unknown: "Other"
        }
    }

    /// The value a form starts from: unknown kinds become "other", as the server does.
    var editable: CaseKind {
        if case .unknown = self { return .other }
        return self
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.init(rawValue: try container.decode(String.self))
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// One case as the API returns it (`caseJson` in src/lib/server/api.js).
struct SlopCase: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    var title: String
    var place: String
    var lat: Double
    var lng: Double
    var kind: CaseKind
    var status: CaseStatus
    /// YYYY-MM-DD
    var spottedOn: String
    var diagnosis: String
    /// Relative, like "/img/cases/1/before-ab12cd34.jpg", or nil.
    var beforeURL: String?
    /// Milliseconds since 1970.
    var createdAt: Int
    var updatedAt: Int

    enum CodingKeys: String, CodingKey {
        case id, title, place, lat, lng, kind, status, diagnosis
        case spottedOn = "spotted_on"
        case beforeURL = "before_url"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }
}

/// One try at fixing a case (`attemptJson`).
struct Attempt: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    var caseID: Int
    /// YYYY-MM-DD
    var attemptedOn: String
    var worked: Bool
    var notes: String
    var imageURL: String?
    var createdAt: Int

    enum CodingKeys: String, CodingKey {
        case id, worked, notes
        case caseID = "case_id"
        case attemptedOn = "attempted_on"
        case imageURL = "image_url"
        case createdAt = "created_at"
    }

    var hasImage: Bool { !(imageURL ?? "").isEmpty }
}

/// A case with its treatment log, oldest attempt first: `{ case, attempts }`.
struct CaseFile: Codable, Hashable, Sendable {
    var record: SlopCase
    var attempts: [Attempt]

    enum CodingKeys: String, CodingKey {
        case record = "case"
        case attempts
    }
}

// MARK: - Response bodies

struct CaseList: Codable, Sendable {
    var cases: [SlopCase]
}

struct TokenResponse: Codable, Sendable {
    var token: String
}

struct SessionStatus: Codable, Sendable {
    var admin: Bool
}

struct DeletedResponse: Codable, Sendable {
    var deleted: Int
}

/// `{ error, errors? }`
struct ErrorBody: Codable, Sendable {
    var error: String?
    var errors: [String: String]?
}

// MARK: - Request bodies

struct SignInBody: Codable, Sendable {
    var key: String
}

/// The case form. `before` is the photo as base64; nil leaves it out of the JSON.
struct CaseFields: Codable, Equatable, Sendable {
    var title: String
    var place: String
    var lat: Double
    var lng: Double
    var kind: String
    var spottedOn: String
    var diagnosis: String
    var before: String?

    enum CodingKeys: String, CodingKey {
        case title, place, lat, lng, kind, diagnosis, before
        case spottedOn = "spotted_on"
    }
}

/// The attempt form. `image` is base64; nil keeps the saved image when editing.
struct AttemptFields: Codable, Equatable, Sendable {
    var attemptedOn: String
    var worked: Bool
    var notes: String
    var image: String?

    enum CodingKeys: String, CodingKey {
        case worked, notes, image
        case attemptedOn = "attempted_on"
    }
}

// MARK: - Pin

/// A point on the map, as the forms hold it.
struct Pin: Hashable, Sendable {
    var latitude: Double
    var longitude: Double

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Six decimals (about 10 cm), as the web forms round.
    func rounded() -> Pin {
        Pin(
            latitude: (latitude * 1e6).rounded() / 1e6,
            longitude: (longitude * 1e6).rounded() / 1e6
        )
    }

    var isValid: Bool {
        latitude.isFinite && longitude.isFinite && abs(latitude) <= 90 && abs(longitude) <= 180
    }
}
