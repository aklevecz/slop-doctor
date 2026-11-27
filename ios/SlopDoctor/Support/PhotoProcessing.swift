import CoreGraphics
import Foundation
import ImageIO

/// Where and when a photo was taken, read from its EXIF data.
struct PhotoMetadata: Equatable, Sendable {
    var latitude: Double?
    var longitude: Double?
    /// YYYY-MM-DD, from DateTimeOriginal.
    var date: String?

    var pin: Pin? {
        guard let latitude, let longitude else { return nil }
        return Pin(latitude: latitude, longitude: longitude)
    }
}

/// Pure image functions: read a photo's location and date (src/lib/exif.js), and shrink it
/// for upload (src/lib/image.js). Safe to call off the main thread.
enum PhotoProcessing {
    static let maxSide = 2000
    static let jpegQuality = 0.86

    /// GPS position and capture date, or nils for whatever the data doesn't have.
    static func readMetadata(from data: Data) -> PhotoMetadata {
        var result = PhotoMetadata()
        guard
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            CGImageSourceGetCount(source) > 0,
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
        else { return result }

        if let gps = properties[kCGImagePropertyGPSDictionary as String] as? [String: Any],
           let lat = number(gps[kCGImagePropertyGPSLatitude as String]),
           let lng = number(gps[kCGImagePropertyGPSLongitude as String]),
           let latRef = gps[kCGImagePropertyGPSLatitudeRef as String] as? String,
           let lngRef = gps[kCGImagePropertyGPSLongitudeRef as String] as? String,
           lat.isFinite, lng.isFinite, abs(lat) <= 90, abs(lng) <= 180,
           !(lat == 0 && lng == 0) {
            result.latitude = latRef.uppercased().hasPrefix("S") ? -abs(lat) : abs(lat)
            result.longitude = lngRef.uppercased().hasPrefix("W") ? -abs(lng) : abs(lng)
        }

        if let exif = properties[kCGImagePropertyExifDictionary as String] as? [String: Any],
           let taken = exif[kCGImagePropertyExifDateTimeOriginal as String] as? String {
            result.date = ymd(fromExif: taken)
        }
        return result
    }

    /// "2026:10:03 14:22:01" → "2026-10-03"; nil for zeroed or malformed dates.
    static func ymd(fromExif text: String) -> String? {
        let day = text.prefix(10)
        let parts = day.split(separator: ":", omittingEmptySubsequences: false)
        guard day.count == 10, parts.count == 3, parts[0] != "0000" else { return nil }
        let ymd = "\(parts[0])-\(parts[1])-\(parts[2])"
        return Format.isValidYMD(ymd) ? ymd : nil
    }

    /// The photo as an upright JPEG at most `maxSide` pixels on its long side, flattened onto
    /// white and re-encoded without any metadata (so no GPS). Nil when it isn't an image.
    static func prepareForUpload(_ data: Data, maxSide: Int = PhotoProcessing.maxSide, quality: Double = PhotoProcessing.jpegQuality) -> Data? {
        guard
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            CGImageSourceGetCount(source) > 0
        else { return nil }

        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
        let width = number(properties?[kCGImagePropertyPixelWidth as String]).map { Int($0) } ?? maxSide
        let height = number(properties?[kCGImagePropertyPixelHeight as String]).map { Int($0) } ?? maxSide
        let longSide = max(1, min(maxSide, max(width, height)))

        let options: [String: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways as String: true,
            kCGImageSourceCreateThumbnailWithTransform as String: true,
            kCGImageSourceThumbnailMaxPixelSize as String: longSide,
            kCGImageSourceShouldCacheImmediately as String: true,
        ]
        guard let scaled = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }

        // JPEG has no alpha: draw onto white so transparent areas don't turn black.
        let outWidth = scaled.width
        let outHeight = scaled.height
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: outWidth,
            height: outHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: outWidth, height: outHeight)
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(rect)
        context.interpolationQuality = .high
        context.draw(scaled, in: rect)
        guard let flat = context.makeImage() else { return nil }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output as CFMutableData, "public.jpeg" as CFString, 1, nil
        ) else { return nil }
        let encodeOptions: [String: Any] = [
            kCGImageDestinationLossyCompressionQuality as String: quality,
        ]
        CGImageDestinationAddImage(destination, flat, encodeOptions as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }

    /// Width and height in pixels, as stored (before any EXIF rotation).
    static func pixelSize(of data: Data) -> (width: Int, height: Int)? {
        guard
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            CGImageSourceGetCount(source) > 0,
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any],
            let width = number(properties[kCGImagePropertyPixelWidth as String]),
            let height = number(properties[kCGImagePropertyPixelHeight as String])
        else { return nil }
        return (Int(width), Int(height))
    }

    private static func number(_ value: Any?) -> Double? {
        (value as? NSNumber)?.doubleValue
    }
}
