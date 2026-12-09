#if os(macOS)
    import CoreAudio
    import Darwin

    /// A process that Core Audio knows, and whether it plays to an output device now.
    struct AudioProcess: Equatable, Sendable {
        let pid: pid_t
        let playsOutput: Bool
    }

    /// Tells whether an app other than Tunerr plays sound. A Mac has no audio session to give this hint, so the watcher
    /// reads Core Audio's process list. Core Audio notifies when a process comes or goes, but not when a process that
    /// stays starts or stops its output, so the renderer reads the list again each second while the Scene plays.
    struct OtherAudioWatcher: Sendable {
        static let interval = Duration.seconds(1)

        /// Tunerr's own process, which plays the Scene.
        var ownPID = getpid()
        var readProcesses: @Sendable () -> [AudioProcess] = OtherAudioWatcher.coreAudioProcesses

        /// Whether any process other than Tunerr plays to an output device.
        func othersPlay() -> Bool {
            readProcesses().contains { $0.pid != ownPID && $0.playsOutput }
        }

        /// The processes that use audio now. Empty when Core Audio does not answer, so that the Scene does not duck.
        static func coreAudioProcesses() -> [AudioProcess] {
            let system = AudioObjectID(kAudioObjectSystemObject)
            var address = address(kAudioHardwarePropertyProcessObjectList)
            var size: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
            var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
            guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
            return ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size).compactMap { process in
                guard let pid = read(kAudioProcessPropertyPID, of: process),
                    let output = read(kAudioProcessPropertyIsRunningOutput, of: process)
                else { return nil }
                return AudioProcess(pid: pid_t(bitPattern: pid), playsOutput: output != 0)
            }
        }

        private static func read(_ selector: AudioObjectPropertySelector, of object: AudioObjectID) -> UInt32? {
            var address = address(selector)
            var value: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : nil
        }

        private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
            AudioObjectPropertyAddress(
                mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        }
    }
#endif
