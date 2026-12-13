import CoreLocation
import Foundation
import ImageIO
import UIKit

struct ExtractedPhotoMetadata: Sendable {
    let capturedAt: Date?
    let coordinateWGS84: CLLocationCoordinate2D?

    /// Returns an in-memory coordinate aligned to MapKit's Mainland China GCJ-02 frame when inside China.
    var mapKitAlignedCoordinate: CLLocationCoordinate2D? {
        guard let wgs = coordinateWGS84 else { return nil }
        return CoordinateConverter.wgs84ToMapKitCompatible(wgs)
    }
}

struct ProcessedPhotoBundle: Sendable {
    let fullData: Data
    let thumbnailData: Data
    let metadata: ExtractedPhotoMetadata
}

/// Downsamples photos to <=2048px full + <=400px thumb, extracts EXIF GPS/Date, and caches decoded thumbnails.
enum ImageProcessingService {
    static func processRawImageData(_ data: Data) -> ProcessedPhotoBundle? {
        let metadata = extractEXIF(from: data)
        guard let sourceImage = UIImage(data: data) else { return nil }

        let fullImage = resize(image: sourceImage, maxDimension: 2048)
        let thumbImage = resize(image: sourceImage, maxDimension: 400)

        let fullData = fullImage.jpegData(compressionQuality: 0.80) ?? data
        let thumbData = thumbImage.jpegData(compressionQuality: 0.75) ?? fullData

        return ProcessedPhotoBundle(fullData: fullData, thumbnailData: thumbData, metadata: metadata)
    }

    static func extractEXIF(from data: Data) -> ExtractedPhotoMetadata {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return ExtractedPhotoMetadata(capturedAt: nil, coordinateWGS84: nil)
        }

        // Parse EXIF DateTimeOriginal
        var date: Date?
        if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any],
           let dateStr = exif[kCGImagePropertyExifDateTimeOriginal] as? String {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
            formatter.locale = Locale(identifier: "en_US_POSIX")
            date = formatter.date(from: dateStr)
        }

        // Parse GPS Lat/Lon
        var coord: CLLocationCoordinate2D?
        if let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any],
           var lat = gps[kCGImagePropertyGPSLatitude] as? Double,
           var lon = gps[kCGImagePropertyGPSLongitude] as? Double {
            if let latRef = gps[kCGImagePropertyGPSLatitudeRef] as? String, latRef == "S" {
                lat = -abs(lat)
            }
            if let lonRef = gps[kCGImagePropertyGPSLongitudeRef] as? String, lonRef == "W" {
                lon = -abs(lon)
            }
            if CLLocationCoordinate2DIsValid(CLLocationCoordinate2D(latitude: lat, longitude: lon)) {
                coord = CLLocationCoordinate2D(latitude: lat, longitude: lon)
            }
        }

        return ExtractedPhotoMetadata(capturedAt: date, coordinateWGS84: coord)
    }

    private static func resize(image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return image }
        let ratio = maxDimension / longest
        let targetSize = CGSize(width: size.width * ratio, height: size.height * ratio)

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
}

/// Memory-safe LRU thumbnail cache for smooth 120fps map photo-pins and masonry scrolling.
@MainActor
final class ThumbnailCache {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 180
        cache.totalCostLimit = 32 * 1024 * 1024
    }

    func image(forKey key: String, data: Data?) -> UIImage? {
        if let cached = cache.object(forKey: key as NSString) {
            return cached
        }
        guard let data, let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: key as NSString, cost: data.count)
        return image
    }

    func invalidate(forKey key: String) {
        cache.removeObject(forKey: key as NSString)
    }
}

/// Lightweight WGS-84 to Mainland China GCJ-02 conversion solely for EXIF-to-MapKit matching.
enum CoordinateConverter {
    private static let a: Double = 6378245.0
    private static let ee: Double = 0.00669342162296594323

    static func isInsideMainlandChina(_ coord: CLLocationCoordinate2D) -> Bool {
        coord.longitude >= 72.004 && coord.longitude <= 137.8347 &&
        coord.latitude >= 0.8293 && coord.latitude <= 55.8271
    }

    static func wgs84ToMapKitCompatible(_ wgs: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        guard isInsideMainlandChina(wgs) else { return wgs }
        let dLat = transformLat(x: wgs.longitude - 105.0, y: wgs.latitude - 35.0)
        let dLon = transformLon(x: wgs.longitude - 105.0, y: wgs.latitude - 35.0)
        let radLat = wgs.latitude / 180.0 * .pi
        var magic = sin(radLat)
        magic = 1 - ee * magic * magic
        let sqrtMagic = sqrt(magic)
        let adjLat = (dLat * 180.0) / ((a * (1 - ee)) / (magic * sqrtMagic) * .pi)
        let adjLon = (dLon * 180.0) / (a / sqrtMagic * cos(radLat) * .pi)
        return CLLocationCoordinate2D(latitude: wgs.latitude + adjLat, longitude: wgs.longitude + adjLon)
    }

    private static func transformLat(x: Double, y: Double) -> Double {
        var ret = -100.0 + 2.0 * x + 3.0 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * sqrt(abs(x))
        ret += (20.0 * sin(6.0 * x * .pi) + 20.0 * sin(2.0 * x * .pi)) * 2.0 / 3.0
        ret += (20.0 * sin(y * .pi) + 40.0 * sin(y / 3.0 * .pi)) * 2.0 / 3.0
        ret += (160.0 * sin(y / 12.0 * .pi) + 320.0 * sin(y * .pi / 30.0)) * 2.0 / 3.0
        return ret
    }

    private static func transformLon(x: Double, y: Double) -> Double {
        var ret = 300.0 + x + 2.0 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * sqrt(abs(x))
        ret += (20.0 * sin(6.0 * x * .pi) + 20.0 * sin(2.0 * x * .pi)) * 2.0 / 3.0
        ret += (20.0 * sin(x * .pi) + 40.0 * sin(x / 3.0 * .pi)) * 2.0 / 3.0
        ret += (150.0 * sin(x / 12.0 * .pi) + 300.0 * sin(x / 30.0 * .pi)) * 2.0 / 3.0
        return ret
    }
}
