import Common
import PlayerLayout
import SwiftUI
import UIKit

/// The bottom of the player's Section before SwiftUI measures the head, from UIKit's fonts: the Scene name wrapped
/// at the width it gets, then the Section's line. The UI test `HeadEstimateUITests` checks it against the measured
/// head, so it fails if `PlayerScreen.titleFont` or the head's layout changes without this.
enum HeadEstimate {
    @MainActor
    static func bottom(title: String, screenWidth: Double, typeSize: DynamicTypeSize) -> Double {
        let size = UIContentSizeCategory(min(typeSize, PlayerScreen.headTypeLimit))
        let traits = UITraitCollection(preferredContentSizeCategory: size)
        let name = text(title, font: titleFont(traits), width: nameWidth(screenWidth))
        let section = UIFont.preferredFont(forTextStyle: .callout, compatibleWith: traits).lineHeight
        return PanelLayout.headTop + name + PlayerScreen.headSpacing + section
    }

    /// The width that the Scene name wraps at: the screen less its side margins and the test panel button's place.
    static func nameWidth(_ screenWidth: Double) -> Double {
        screenWidth - 2 * PanelLayout.sideMargin - PanelLayout.testButtonSize
    }

    /// `PlayerScreen.titleFont` in UIKit: the large title style, serif, semibold.
    private static func titleFont(_ traits: UITraitCollection) -> UIFont {
        let base = UIFont.preferredFont(forTextStyle: .largeTitle, compatibleWith: traits)
        let descriptor = (base.fontDescriptor.withDesign(.serif) ?? base.fontDescriptor)
            .addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: UIFont.Weight.semibold]])
        return UIFont(descriptor: descriptor, size: 0)
    }

    /// The height of `string` in `font`, wrapped at `width`.
    private static func text(_ string: String, font: UIFont, width: Double) -> Double {
        let bounds = (string as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font], context: nil)
        return bounds.height
    }
}
