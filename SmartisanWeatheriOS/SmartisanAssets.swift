import SwiftUI
import UIKit

enum SmartisanAssets {
    static func image(named name: String) -> UIImage? {
        let split = name.split(separator: ".", omittingEmptySubsequences: false)
        let isNinePatch = name.hasSuffix(".9")
        let resource = isNinePatch ? name : String(split.first ?? Substring(name))
        guard let path = Bundle.main.path(forResource: resource, ofType: "png", inDirectory: "SmartisanAssets"),
              let source = UIImage(contentsOfFile: path) else { return nil }
        guard isNinePatch, let cg = source.cgImage,
              let cropped = cg.cropping(to: CGRect(x: 1, y: 1, width: cg.width - 2, height: cg.height - 2)) else {
            return source
        }
        return UIImage(cgImage: cropped, scale: source.scale, orientation: source.imageOrientation)
    }
}

struct SmartisanImage: View {
    let name: String
    var contentMode: ContentMode = .fit

    var body: some View {
        if let image = SmartisanAssets.image(named: name) {
            Image(uiImage: image).resizable().aspectRatio(contentMode: contentMode)
        } else {
            Color.clear
        }
    }
}

struct NinePatchBackground: View {
    let name: String

    var body: some View {
        if let image = SmartisanAssets.image(named: name) {
            Image(uiImage: image)
                .resizable(capInsets: EdgeInsets(top: 28, leading: 28, bottom: 28, trailing: 28), resizingMode: .stretch)
        } else {
            RoundedRectangle(cornerRadius: 9).fill(.white.opacity(0.75))
        }
    }
}
