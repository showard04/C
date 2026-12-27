import UIKit

private struct SendableImage: @unchecked Sendable {
    let value: UIImage
}

enum PhotoUploadEncoder {
    static func jpegData(from image: UIImage) async -> Data? {
        let work = SendableImage(value: image)
        return await Task.detached(priority: .userInitiated) {
            let maximumPixelDimension: CGFloat = 2048
            let image = work.value
            let originalWidth = image.size.width * image.scale
            let originalHeight = image.size.height * image.scale
            guard originalWidth > 0, originalHeight > 0 else { return nil }

            let reduction = min(1, maximumPixelDimension / max(originalWidth, originalHeight))
            let outputSize = CGSize(
                width: max(1, (originalWidth * reduction).rounded(.down)),
                height: max(1, (originalHeight * reduction).rounded(.down))
            )
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let renderer = UIGraphicsImageRenderer(size: outputSize, format: format)
            let resized = renderer.image { _ in
                image.draw(in: CGRect(origin: .zero, size: outputSize))
            }
            return resized.jpegData(compressionQuality: 0.82)
        }.value
    }
}
