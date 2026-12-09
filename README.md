# Tunerr

Tunerr plays ambient soundscapes on iPhone and Mac. On the Mac it lives in the menu bar. Pick a scene, such as Forest, Rain storm, Cafe or a lo-fi beat, and a Purpose: Relax, Focus or Sleep. The scene keeps changing slowly while it plays, and the Purpose sets how busy it gets. Noise is white, pink and brown noise made on the device.

The code is Swift, SwiftUI and AVAudioEngine. The iPhone app needs iOS 27, and the Mac app needs macOS 27.

## Build it

You need a Mac with macOS 27, Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
git clone https://github.com/oribarilan/tunerr.git
cd tunerr
xcodegen generate
xcodebuild -scheme TunerrMac -destination 'platform=macOS' build
xcodebuild -scheme Tunerr -destination 'platform=iOS Simulator,name=iPhone 18 Pro' build
```

You can also open `Tunerr.xcodeproj` in Xcode after `xcodegen generate` and run either scheme. Without any setup, both apps are signed to run on your own Mac or simulator only. To sign with your own team, see [CONTRIBUTING.md](CONTRIBUTING.md).

To run the tests of the shared code:

```sh
cd Core
swift test --skip tenMinutes
```

## Why some scenes are missing in your build

Nine scenes play field recordings from [Freesound](https://freesound.org): Forest, Rain storm, Rain on a tent, Night meadow, Campfire, Ocean beach, Cafe, Library and Train ride. Other people made those recordings and shared them under CC0 and CC BY, so this repository does not publish them as source. They live in a private companion repository, and the released apps include them.

A clone without the recordings still builds and runs. Each build prints one warning about the missing recordings, and the apps hide those nine scenes. The six music scenes (Lo-fi, Lounge, Techno, Jam, Kalimba and Drift) and Noise work as usual. Tests that need a recording skip with a note.

[CREDITS](CREDITS) lists every recording with its author, its license and a link to its Freesound page.

## Licenses

- Everything in this repository is under the MIT license in [LICENSE](LICENSE), except the rendered music and the app icon.
- The rendered music in the six music folders of `Resources/Audio/` is CC0 1.0, as [AUDIO-LICENSE](AUDIO-LICENSE) says.
- The recordings keep their own licenses, listed in [CREDITS](CREDITS).
- Neither license covers the name Tunerr or the app icon. [NOTICE](NOTICE) says who holds them.

## Contributing

[CONTRIBUTING.md](CONTRIBUTING.md) covers the build, the tests, the lint and how to propose a change. Coding agents read [AGENTS.md](AGENTS.md).
