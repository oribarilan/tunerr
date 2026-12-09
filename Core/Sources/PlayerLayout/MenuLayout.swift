/// Where the Mac menu puts its parts, in points. The values follow design D in `showcases/tunerr-mac.html`, with the
/// card of option B that the owner picked on 2026-12-03.
public enum MenuLayout {
    /// The menu's width, without its shadow.
    public static let width = 312.0
    /// The space between the menu's edge and its card, rows and sections.
    public static let inset = 6.0
    public static let cardWidth = width - 2 * inset
    public static let cardHeight = 150.0
    public static let cardCorner = 9.0
    /// The land fills this share of the card's height, from the bottom.
    public static let landShare = 0.5
    /// The lowest point of the card's words, the Purpose label, the Scene name and the Section, below the top of the
    /// card, with a little space. A window in the card's art stays below it.
    public static let cardWordsBottom = 70.0
    /// The near crest, below the top of the card. The play button sits on it in every Scene.
    public static let crest = 125.0
    /// The play button's centre, from the left of the card. The kind, the name and the Section take the left side.
    public static let playX = 258.0
    public static let playDiameter = 46.0
    /// The play button's centre is this far above the crest.
    public static let playAboveCrest = 7.0
    /// How much larger the details stand in the card than the card's scale-down gives, so they read at its size.
    public static let cardDetailScale = 1.8
    /// A row of the scene list, as a menu item.
    public static let rowHeight = 26.0
    /// The menu window's corner radius and its distance below the menu bar.
    public static let panelCorner = 12.0
    public static let panelGap = 1.0
    /// How long a section takes to open or close, and the window to grow or shrink with it.
    public static let sectionSeconds = 0.25
    /// How long after an open the menu's first fit to its content may take. That fit does not animate.
    public static let settleDelay = Duration.milliseconds(150)
}
