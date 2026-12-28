import SwiftUI
import UIKit
import ImageIO

/// Assets 以文件夹引用打包。按目录读取散装图片，避免 SwiftUI 在 Assets.xcassets 中查找路径名。
enum BundleArtwork {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 48 * 1024 * 1024
        return cache
    }()

    static func load(_ name: String, in directory: String, type: String = "png") -> UIImage? {
        let key = "\(directory)/\(name).\(type)" as NSString
        if let image = cache.object(forKey: key) { return image }
        guard let url = Bundle.main.url(forResource: name, withExtension: type,
                                        subdirectory: "Assets/" + directory),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let pixels = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            assertionFailure("缺少图像或解码失败：\(key)")
            return nil
        }
        let image = UIImage(cgImage: pixels)
        cache.setObject(image, forKey: key, cost: pixels.bytesPerRow * pixels.height)
        return image
    }

    @MainActor @ViewBuilder static func image(_ name: String, in directory: String, type: String = "png") -> some View {
        if let image = load(name, in: directory, type: type) {
            Image(uiImage: image).renderingMode(.original).resizable()
        }
    }
}
