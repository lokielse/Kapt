import AVFoundation
import CoreAudio
import Observation

/// Microphone level for the record button's ripples. Kap shows them while the average FFT magnitude is
/// ≥ 36/255; an RMS above −45 dBFS is the equivalent "someone is speaking" level here.
@MainActor @Observable
final class MicLevelMonitor {
    static let thresholdDB: Float = -45
    private(set) var isAboveThreshold = false
    @ObservationIgnored private var engine: AVAudioEngine?

    func start(deviceUID: String?) {
        stop()
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { return }
        let engine = AVAudioEngine()
        let input = engine.inputNode
        if let deviceUID, var deviceID = Self.audioDeviceID(forUID: deviceUID), let unit = input.audioUnit {
            AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
                                 &deviceID, UInt32(MemoryLayout<AudioDeviceID>.size))
        }
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0 else { return }
        input.installTap(onBus: 0, bufferSize: 2048, format: format, block: Self.makeTap { [weak self] level in
            Task { @MainActor in self?.isAboveThreshold = level > Self.thresholdDB }
        })
        do {
            try engine.start()
            self.engine = engine
        } catch {
            input.removeTap(onBus: 0)
        }
    }

    func stop() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        isAboveThreshold = false
    }

    /// Built outside the main actor: the tap runs on the audio thread, and a closure written inside this
    /// `@MainActor` type would inherit main-actor isolation and trap there (Swift 6 runtime check).
    nonisolated private static func makeTap(onLevel: @escaping @Sendable (Float) -> Void) -> AVAudioNodeTapBlock {
        { buffer, _ in onLevel(rmsDecibels(buffer)) }
    }

    nonisolated private static func rmsDecibels(_ buffer: AVAudioPCMBuffer) -> Float {
        guard let data = buffer.floatChannelData, buffer.frameLength > 0 else { return -160 }
        let samples = UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength))
        let mean = samples.reduce(Float(0)) { $0 + $1 * $1 } / Float(samples.count)
        return 10 * log10(max(mean, 1e-16))
    }

    nonisolated private static func audioDeviceID(forUID uid: String) -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyTranslateUIDToDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var cfUID = uid as CFString
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = withUnsafeMutablePointer(to: &cfUID) { uidPointer in
            AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address,
                                       UInt32(MemoryLayout<CFString>.size), uidPointer, &size, &deviceID)
        }
        return status == noErr && deviceID != 0 ? deviceID : nil
    }
}
