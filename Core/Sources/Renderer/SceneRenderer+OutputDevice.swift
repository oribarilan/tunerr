#if os(macOS)
    import AVFoundation
    import CoreAudio

    /// A Mac has no audio session to say why the output changed. When the engine stops for a change of audio hardware,
    /// the renderer checks whether the device it played on still exists: if it went away, as when headphones are
    /// unplugged or AirPods disconnect, the Scene pauses; if the listener picked another output, the Scene goes on there.
    extension SceneRenderer {
        /// The device the engine plays on now. Nil in offline rendering.
        var currentOutputDevice: AudioDeviceID? {
            engine.isInManualRenderingMode ? nil : engine.outputNode.auAudioUnit.deviceID
        }

        /// What a change of audio hardware means for the Scene on this Mac.
        func outputChange() -> SessionEvent {
            let gone = outputDevice.map { !Self.deviceIsAlive($0) } ?? false
            return .routeChanged(oldDeviceUnavailable: gone)
        }

        /// Whether the system still has the device and it works. A device that went away has no such property.
        static func deviceIsAlive(_ device: AudioDeviceID) -> Bool {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceIsAlive, mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain)
            var alive: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &alive)
            return status == noErr && alive != 0
        }
    }
#endif
