import CoreGraphics

/// Where Home's lands, captions and Purpose words stand for the stream's motion. A page `offset` pages below the
/// current one (negative above it) slides with its own share; with Reduce Motion nothing slides, and the pages, the
/// captions and the words crossfade in place.
public enum ListenLayout {
    /// How far the land and the caption move for one page, in points.
    static let landTravel = 420.0
    static let captionTravel = 260.0
    /// How far the captions slide in from the side during a sideways swipe.
    static let captionShift = 120.0
    /// The distance between two Purpose words' middles at rest.
    static let wordSpacing = 134.0

    /// The top of the Purpose words' frame, below the top inset.
    public static let purposeWordsTop = 44.0
    /// The kind row's middle, below the top of the Purpose words' frame.
    public static let kindRowOffset = 72.0
    /// The height of a kind word's pill.
    public static let kindPillHeight = 28.0
    /// The height of a kind word's hit area, and its least width.
    public static let kindHitSize = 44.0
    /// The swipe hint's middle, below the top of the Purpose words' frame: above it.
    public static let swipeHintY = -8.0
    /// The least distance from the kind row's middle down to the middle of Home's sun or moon: the pill's lower half,
    /// the disc with its bright inner glow, and a little space.
    static let sunBelowKindRow = 63.0
    /// The pull indicator's base, below the top inset.
    public static let pullIndicatorY = 166.0

    /// The kind row's middle on a screen with the top inset `topInset`.
    public static func kindRowMiddle(topInset: Double) -> Double {
        topInset + purposeWordsTop + kindRowOffset
    }

    /// The lowest point of Home's words over the art, the kind row's pills, from the kind row's middle.
    public static func wordsBottom(kindRowY: Double) -> Double {
        kindRowY + kindPillHeight / 2
    }

    /// Where Home draws the sun or the moon whose arc puts its middle at `point`: there, or lower so that it stays
    /// `sunBelowKindRow` below the kind row's middle at `kindRowY`.
    static func sunCentre(onArc point: CGPoint, kindRowY: Double) -> CGPoint {
        CGPoint(x: point.x, y: max(point.y, kindRowY + sunBelowKindRow))
    }

    /// How far a page's land has risen, in points. `pull` is how far the art follows a pull down.
    public static func landRise(offset: Double, pull: Double, reduceMotion: Bool) -> Double {
        reduceMotion ? 0 : -offset * landTravel - pull * 0.6
    }

    /// A page fades as it leaves upward, and in its last quarter page down: there its far land is still on screen.
    /// With Reduce Motion each page fades in and out in place.
    public static func landOpacity(offset: Double, reduceMotion: Bool) -> Double {
        if reduceMotion { return max(0, 1 - abs(offset)) }
        return offset >= 0 ? min(1, (1 - offset) * 4) : max(0, 1 + offset * 2.2)
    }

    /// How far a page's caption has moved from its place: up and down with the stream and the pull, and sideways
    /// with the swipe and with a new Purpose's captions coming in.
    public static func captionShift(
        offset: Double, swipe: Double, entering: Double, pull: Double, reduceMotion: Bool
    ) -> CGSize {
        if reduceMotion { return .zero }
        return CGSize(width: (entering - swipe) * captionShift, height: offset * captionTravel + pull * 0.8)
    }

    public static func captionOpacity(offset: Double, swipe: Double, entering: Double, reduceMotion: Bool) -> Double {
        let paging = reduceMotion ? max(0, 1 - abs(offset)) : max(0, 1 - abs(offset) * 1.6)
        return paging * kindRowOpacity(swipe: swipe, entering: entering)
    }

    /// The kind row fades with the current page's caption during a sideways swipe. Gone by 85% of a swipe, so neither
    /// Purpose's captions or row show halfway out at the seam between them.
    public static func kindRowOpacity(swipe: Double, entering: Double) -> Double {
        1 - min(1, abs(swipe - entering) / 0.85)
    }

    /// Where a Purpose word stands and how it shows, from its word place (see `ListenMotion.wordPlace(of:)`): its
    /// distance from the middle in points, its scale and its opacity. With Reduce Motion the words stay at their
    /// places: the current set fades out and the next set fades in halfway through the swipe.
    public static func word(
        place: Double, restPlace: Double, nextRestPlace: Double, blend: Double, reduceMotion: Bool
    ) -> (x: Double, scale: Double, opacity: Double) {
        if reduceMotion {
            let shown = blend < 0.5 ? restPlace : nextRestPlace
            let fade = abs(1 - 2 * blend)
            return (shown * wordSpacing, shown == 0 ? 1 : 0.38, (shown == 0 ? 1 : 0.55) * fade)
        }
        let away = min(1, abs(place))
        return (place * wordSpacing, 1 - 0.62 * away, abs(place) > 1.25 ? 0 : 1 - 0.45 * away)
    }
}
