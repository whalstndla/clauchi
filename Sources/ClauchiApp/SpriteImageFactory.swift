import AppKit
import ClauchiCore

// PixelGrid → NSImage. 보간은 뷰 쪽 .interpolation(.none) 으로 끈다 (스펙 §8)
@MainActor
enum SpriteImageFactory {
    private static var cache: [String: NSImage] = [:]

    // variant가 기본이 아니면 변종 색으로 재채색한 이미지를 만든다 (캐시 키에 변종 포함)
    static func image(for grid: PixelGrid, cacheKey: String,
                      variant: PetVariant = .normal) -> NSImage {
        let fullKey = variant == .normal ? cacheKey : "\(cacheKey)-\(variant.rawValue)"
        if let cached = cache[fullKey] { return cached }
        let source = grid.recolored(for: variant)
        var bytes = Data(capacity: source.pixels.count * 4)
        for pixel in source.pixels {
            bytes.append(UInt8((pixel >> 24) & 0xFF))   // R
            bytes.append(UInt8((pixel >> 16) & 0xFF))   // G
            bytes.append(UInt8((pixel >> 8) & 0xFF))    // B
            bytes.append(UInt8(pixel & 0xFF))           // A
        }
        let provider = CGDataProvider(data: bytes as CFData)!
        let cgImage = CGImage(
            width: source.width, height: source.height,
            bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: source.width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false,
            intent: .defaultIntent)!
        let image = NSImage(cgImage: cgImage,
                            size: NSSize(width: source.width, height: source.height))
        cache[fullKey] = image
        return image
    }
}
