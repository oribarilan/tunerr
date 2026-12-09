/// Where the player's controls sit, in points. Every Scene uses these places, and its art fits around them. The values
/// follow P5 Land panel in `showcases/tunerr-horizon-player.html`.
public enum PanelLayout {
    /// The crest of the panel at its Home height, above the bottom of the screen.
    public static let homeCrest = 118.0
    /// How far the panel rises while the controls show.
    public static let controlsLift = 108.0
    /// How far the panel rises with Tune open, on a screen tall enough.
    public static let tuneLift = 470.0
    /// With Tune open, at least this much of the screen stays above the crest for the sky, the name and the Section.
    public static let skyAboveTune = 260.0
    public static let playDiameter = 72.0
    /// The play button's centre is this far above the crest.
    public static let playAboveCrest = 6.0
    /// The Dials and the Tune rows start this far below the crest.
    public static let bodyBelowCrest = 66.0
    public static let dialsHeight = 64.0
    /// The control bar sits on the bottom safe area.
    public static let barHeight = 58.0
    /// The top of the Scene name, below the top of the screen. The Purpose label sits above the name, clear of the
    /// player's close button, and the Section below it.
    public static let headTop = 132.0
    public static let sideMargin = 24.0
    /// The side of the test panel button. With Show test panel on, its top is at `headTop` and its right edge is
    /// `sideMargin` from the right of the screen, beside the Scene name.
    public static let testButtonSize = 44.0
    /// How far a drag can pull the panel past its lowest or highest height, at most.
    static let stretch = 200.0

    /// How far the panel rises above its Home height.
    public static func lift(_ height: Panel.Height, screenHeight: Double) -> Double {
        switch height {
        case .home: 0
        case .controls: controlsLift
        case .tune: max(controlsLift, min(tuneLift, screenHeight - homeCrest - skyAboveTune))
        }
    }

    /// The lift while a drag on the top edge moves the panel from `height`. `distance` is positive downward. Past the
    /// controls height and the Tune height, the panel follows the finger less and less.
    public static func dragLift(from height: Panel.Height, distance: Double, screenHeight: Double) -> Double {
        let lowest = lift(.controls, screenHeight: screenHeight)
        let highest = lift(.tune, screenHeight: screenHeight)
        let lift = lift(height, screenHeight: screenHeight) - distance
        if lift < lowest { return lowest - resist(lowest - lift) }
        if lift > highest { return highest + resist(lift - highest) }
        return lift
    }

    /// The crest's distance from the top of the screen.
    public static func crestY(screenHeight: Double, lift: Double) -> Double {
        screenHeight - homeCrest - lift
    }

    private static func resist(_ overshoot: Double) -> Double {
        overshoot * stretch / (overshoot + stretch)
    }
}
