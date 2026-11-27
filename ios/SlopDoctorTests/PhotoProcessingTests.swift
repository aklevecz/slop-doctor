import CoreGraphics
import ImageIO
import XCTest
@testable import SlopDoctor

final class PhotoProcessingTests: XCTestCase {
    /// The server's test photos, copied into this bundle as the folder "fixtures".
    private func fixture(_ name: String, _ ext: String) throws -> Data {
        let bundle = Bundle(for: PhotoProcessingTests.self)
        let url = try XCTUnwrap(
            bundle.url(forResource: name, withExtension: ext, subdirectory: "fixtures")
                ?? bundle.url(forResource: "fixtures/\(name)", withExtension: ext),
            "Missing fixture \(name).\(ext)"
        )
        return try Data(contentsOf: url)
    }

    // MARK: Metadata

    func testReadsGPSAndDateFromBeforePhoto() throws {
        let meta = PhotoProcessing.readMetadata(from: try fixture("before-gps", "jpg"))
        XCTAssertEqual(try XCTUnwrap(meta.latitude), 34.0476, accuracy: 1e-4)
        XCTAssertEqual(try XCTUnwrap(meta.longitude), -118.2604, accuracy: 1e-4)
        XCTAssertEqual(meta.date, "2026-10-03")
    }

    func testSouthernAndEasternHemispheres() throws {
        let meta = PhotoProcessing.readMetadata(from: try fixture("south-gps", "jpg"))
        XCTAssertEqual(try XCTUnwrap(meta.latitude), -33.8688, accuracy: 1e-4)
        XCTAssertEqual(try XCTUnwrap(meta.longitude), 151.2093, accuracy: 1e-4)
        XCTAssertNil(meta.date)
    }

    func testPhotosWithoutMetadata() throws {
        XCTAssertEqual(PhotoProcessing.readMetadata(from: try fixture("after", "jpg")), PhotoMetadata())
        XCTAssertEqual(PhotoProcessing.readMetadata(from: try fixture("plain", "png")), PhotoMetadata())
    }

    func testNotAnImage() throws {
        XCTAssertEqual(PhotoProcessing.readMetadata(from: try fixture("not-an-image", "jpg")), PhotoMetadata())
        XCTAssertNil(PhotoProcessing.prepareForUpload(try fixture("not-an-image", "jpg")))
        XCTAssertNil(PhotoProcessing.prepareForUpload(Data()))
    }

    // MARK: Downscale

    func testLargePhotoIsShrunkToJPEGWithoutGPS() throws {
        let original = try makeImage(width: 3000, height: 2250, type: "public.jpeg", gps: true)
        XCTAssertNotNil(PhotoProcessing.readMetadata(from: original).latitude, "The generated photo carries GPS")

        let upload = try XCTUnwrap(PhotoProcessing.prepareForUpload(original))
        XCTAssertEqual(Array(upload.prefix(3)), [0xFF, 0xD8, 0xFF], "JPEG")
        let size = try XCTUnwrap(PhotoProcessing.pixelSize(of: upload))
        XCTAssertEqual(max(size.width, size.height), 2000)
        XCTAssertEqual(size.width, 2000)
        XCTAssertEqual(size.height, 1500)

        let source = try XCTUnwrap(CGImageSourceCreateWithData(upload as CFData, nil))
        XCTAssertEqual(CGImageSourceGetType(source) as String?, "public.jpeg")
        let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any])
        XCTAssertNil(properties[kCGImagePropertyGPSDictionary as String], "No GPS in the upload")
        XCTAssertEqual(PhotoProcessing.readMetadata(from: upload), PhotoMetadata())
    }

    func testFixtureWithGPSLosesIt() throws {
        let upload = try XCTUnwrap(PhotoProcessing.prepareForUpload(try fixture("before-gps", "jpg")))
        let size = try XCTUnwrap(PhotoProcessing.pixelSize(of: upload))
        XCTAssertLessThanOrEqual(max(size.width, size.height), 2000)
        XCTAssertNil(PhotoProcessing.readMetadata(from: upload).latitude)
        XCTAssertNil(PhotoProcessing.readMetadata(from: upload).date)
    }

    func testSmallPhotoKeepsItsSize() throws {
        let upload = try XCTUnwrap(PhotoProcessing.prepareForUpload(try fixture("plain", "png")))
        let size = try XCTUnwrap(PhotoProcessing.pixelSize(of: upload))
        XCTAssertEqual(size.width, 64)
        XCTAssertEqual(size.height, 64)
        XCTAssertEqual(Array(upload.prefix(3)), [0xFF, 0xD8, 0xFF])
    }

    func testRotatedPhotoComesOutUpright() throws {
        // Stored landscape, EXIF orientation 6 (rotate 90° clockwise to view).
        let original = try makeImage(width: 3000, height: 2000, type: "public.jpeg", gps: false, orientation: 6)
        let upload = try XCTUnwrap(PhotoProcessing.prepareForUpload(original))
        let size = try XCTUnwrap(PhotoProcessing.pixelSize(of: upload))
        XCTAssertEqual(size.height, 2000)
        XCTAssertLessThan(size.width, size.height)
    }

    func testTransparencyBecomesWhite() throws {
        let original = try makeImage(width: 40, height: 40, type: "public.png", gps: false, transparent: true)
        let upload = try XCTUnwrap(PhotoProcessing.prepareForUpload(original))
        let pixel = try centerPixel(of: upload)
        XCTAssertGreaterThan(pixel.r, 240)
        XCTAssertGreaterThan(pixel.g, 240)
        XCTAssertGreaterThan(pixel.b, 240)
    }

    // MARK: Helpers

    private func makeImage(
        width: Int,
        height: Int,
        type: String,
        gps: Bool,
        orientation: Int? = nil,
        transparent: Bool = false
    ) throws -> Data {
        let context = try XCTUnwrap(CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        if transparent {
            context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        } else {
            context.setFillColor(red: 0.8, green: 0.1, blue: 0.1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.setFillColor(red: 0.1, green: 0.1, blue: 0.8, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height / 2))
        }
        let image = try XCTUnwrap(context.makeImage())

        let output = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(output as CFMutableData, type as CFString, 1, nil))
        var properties: [String: Any] = [:]
        if gps {
            properties[kCGImagePropertyGPSDictionary as String] = [
                kCGImagePropertyGPSLatitude as String: 34.0476,
                kCGImagePropertyGPSLatitudeRef as String: "N",
                kCGImagePropertyGPSLongitude as String: 118.2604,
                kCGImagePropertyGPSLongitudeRef as String: "W",
            ]
        }
        if let orientation {
            properties[kCGImagePropertyOrientation as String] = orientation
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return output as Data
    }

    private func centerPixel(of data: Data) throws -> (r: UInt8, g: UInt8, b: UInt8) {
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var pixel = [UInt8](repeating: 0, count: 4)
        let drawn = pixel.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            // Shift the image so its centre lands on the single pixel.
            context.draw(image, in: CGRect(
                x: -CGFloat(image.width) / 2,
                y: -CGFloat(image.height) / 2,
                width: CGFloat(image.width),
                height: CGFloat(image.height)
            ))
            return true
        }
        XCTAssertTrue(drawn)
        return (pixel[0], pixel[1], pixel[2])
    }
}
