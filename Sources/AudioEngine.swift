import AudioToolbox
import CoreAudio
import Foundation

// MARK: - Audio Output Device Model

struct AudioOutputDevice: Identifiable, Hashable {
    let id: AudioDeviceID
    let uid: String
    let name: String
    let transportType: UInt32
    let supportsSystemVolume: Bool
}

// MARK: - CoreAudio + Async DDC Fallback Engine

final class AudioEngine {
    static let shared = AudioEngine()
    private init() {}

    func outputDevices() -> [AudioOutputDevice] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize
        ) == noErr, dataSize > 0 else {
            return []
        }

        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize,
            &deviceIDs
        ) == noErr else {
            return []
        }

        return deviceIDs.compactMap { devID in
            guard hasOutputStreams(deviceID: devID) else { return nil }
            let name = getStringProperty(deviceID: devID, selector: kAudioObjectPropertyName) ?? "Ses Aygıtı (\(devID))"
            let uid = getStringProperty(deviceID: devID, selector: kAudioDevicePropertyDeviceUID) ?? "\(devID)"
            let transport = getUInt32Property(deviceID: devID, selector: kAudioDevicePropertyTransportType) ?? 0
            let canVol = supportsVirtualVolume(deviceID: devID) || supportsChannelVolume(deviceID: devID)
            return AudioOutputDevice(
                id: devID,
                uid: uid,
                name: name,
                transportType: transport,
                supportsSystemVolume: canVol
            )
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func defaultOutputDeviceID() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var devID: AudioDeviceID = 0
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &devID
        ) == noErr, devID != 0 else {
            return nil
        }
        return devID
    }

    @discardableResult
    func setDefaultOutputDevice(id: AudioDeviceID) -> Bool {
        var mutableID = id
        let size = UInt32(MemoryLayout<AudioDeviceID>.size)

        var outputAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let rc = AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &outputAddr,
            0,
            nil,
            size,
            &mutableID
        )

        var sysAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultSystemOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        _ = AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &sysAddr,
            0,
            nil,
            size,
            &mutableID
        )

        return rc == noErr
    }

    @discardableResult
    func setDefaultOutputDevice(uid: String) -> Bool {
        guard let match = outputDevices().first(where: { $0.uid == uid }) else {
            return false
        }
        return setDefaultOutputDevice(id: match.id)
    }

    /// Ana iş parçacığını kilitlemeden yalnızca CoreAudio sesini anında okur (VirtualMainVolume -> kanal VolumeScalar).
    func getSystemVolumeInstant(for deviceID: AudioDeviceID) -> Float? {
        if let v = getVirtualMainVolume(deviceID: deviceID) {
            return v
        }
        return getChannelVolumeScalar(deviceID: deviceID)
    }

    /// Yalnızca arka plan kuyruğunda çağrılmalıdır.
    func readDDCVolumeBackground() -> Float? {
        guard DDCController.shared.hasExternalDDC,
              let reading = DDCController.shared.readVCP(DDCController.vcpAudioVolume, externalIndex: 0),
              reading.max > 0 else {
            return nil
        }
        return Float(reading.current) / Float(reading.max)
    }

    private let osascriptAudioQueue = DispatchQueue(label: "com.notchdisplay.audio.osascript", qos: .userInitiated)

    @discardableResult
    func setVolume(_ volume: Float, for deviceID: AudioDeviceID) -> Bool {
        guard volume.isFinite else { return false }
        let clamped = max(0, min(1, volume))
        let targetID = (deviceID != 0 ? deviceID : (defaultOutputDeviceID() ?? 0))
        guard targetID != 0 else { return false }

        if setVirtualMainVolume(clamped, deviceID: targetID) || setChannelVolumeScalar(clamped, deviceID: targetID) {
            if clamped > 0.001 {
                _ = setMute(false, for: targetID)
            }
            return true
        }
        if DDCController.shared.hasExternalDDC {
            let raw = UInt16((Double(clamped) * 100.0).rounded())
            DDCController.shared.writeVCPCoalesced(DDCController.vcpAudioVolume, value: raw, externalIndex: 0)
            return true
        }
        // Son çare: CoreAudio/DDC başarısız olduğunda arka planda osascript ses ayarı (main thread bloklanmaz)
        let pct = Int((Double(clamped) * 100.0).rounded())
        osascriptAudioQueue.async {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            task.arguments = ["-e", "set volume output volume \(pct)"]
            task.standardOutput = FileHandle.nullDevice
            task.standardError = FileHandle.nullDevice
            try? task.run()
            task.waitUntilExit()
        }
        return false
    }

    func isMuted(for deviceID: AudioDeviceID) -> Bool {
        let elements: [AudioObjectPropertyElement] = [kAudioObjectPropertyElementMain, 1, 2]
        for elem in elements {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: elem
            )
            guard AudioObjectHasProperty(deviceID, &address) else { continue }
            var muted: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &muted) == noErr {
                return muted != 0
            }
        }
        return false
    }

    @discardableResult
    func setMute(_ muted: Bool, for deviceID: AudioDeviceID) -> Bool {
        let elements: [AudioObjectPropertyElement] = [kAudioObjectPropertyElementMain, 1, 2]
        var anySet = false
        for elem in elements {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: elem
            )
            guard AudioObjectHasProperty(deviceID, &address) else { continue }
            var settable: DarwinBoolean = false
            guard AudioObjectIsPropertySettable(deviceID, &address, &settable) == noErr, settable.boolValue else { continue }
            var value: UInt32 = muted ? 1 : 0
            let size = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &value) == noErr {
                anySet = true
                if elem == kAudioObjectPropertyElementMain { return true }
            }
        }
        if anySet { return true }
        if DDCController.shared.hasExternalDDC {
            DDCController.shared.writeVCPCoalesced(DDCController.vcpAudioMute, value: muted ? 1 : 2, externalIndex: 0)
            return true
        }
        return false
    }

    private func hasOutputStreams(deviceID: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr else {
            return false
        }
        return size > 0
    }

    private func supportsVirtualVolume(deviceID: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return false }
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(deviceID, &address, &settable) == noErr else {
            return false
        }
        return settable.boolValue
    }

    private func getVirtualMainVolume(deviceID: AudioDeviceID) -> Float? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return nil }
        var volume: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &volume) == noErr else {
            return nil
        }
        return max(0, min(1, volume))
    }

    private func setVirtualMainVolume(_ volume: Float, deviceID: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard supportsVirtualVolume(deviceID: deviceID) else { return false }
        var mutableVol: Float32 = volume
        let size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &mutableVol) == noErr
    }

    /// Madde 15: VirtualMainVolume desteklemeyen USB DAC / harici ses cihazları için kanal bazlı VolumeScalar desteği
    private func supportsChannelVolume(deviceID: AudioDeviceID) -> Bool {
        for elem in [kAudioObjectPropertyElementMain, AudioObjectPropertyElement(1), AudioObjectPropertyElement(2)] {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: elem
            )
            guard AudioObjectHasProperty(deviceID, &address) else { continue }
            var settable: DarwinBoolean = false
            if AudioObjectIsPropertySettable(deviceID, &address, &settable) == noErr, settable.boolValue {
                return true
            }
        }
        return false
    }

    private func getChannelVolumeScalar(deviceID: AudioDeviceID) -> Float? {
        var mainAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &mainAddr) {
            var vol: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectGetPropertyData(deviceID, &mainAddr, 0, nil, &size, &vol) == noErr, vol.isFinite {
                return max(0, min(1, vol))
            }
        }
        var sum: Float = 0
        var count: Int = 0
        for ch: UInt32 in [1, 2] {
            var chAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: ch
            )
            guard AudioObjectHasProperty(deviceID, &chAddr) else { continue }
            var vol: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectGetPropertyData(deviceID, &chAddr, 0, nil, &size, &vol) == noErr, vol.isFinite {
                sum += max(0, min(1, vol))
                count += 1
            }
        }
        return count > 0 ? (sum / Float(count)) : nil
    }

    private func setChannelVolumeScalar(_ volume: Float, deviceID: AudioDeviceID) -> Bool {
        var mainAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &mainAddr) {
            var settable: DarwinBoolean = false
            if AudioObjectIsPropertySettable(deviceID, &mainAddr, &settable) == noErr, settable.boolValue {
                var mutableVol: Float32 = volume
                let size = UInt32(MemoryLayout<Float32>.size)
                if AudioObjectSetPropertyData(deviceID, &mainAddr, 0, nil, size, &mutableVol) == noErr {
                    return true
                }
            }
        }
        var anySet = false
        for ch: UInt32 in [1, 2] {
            var chAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: ch
            )
            guard AudioObjectHasProperty(deviceID, &chAddr) else { continue }
            var settable: DarwinBoolean = false
            guard AudioObjectIsPropertySettable(deviceID, &chAddr, &settable) == noErr, settable.boolValue else { continue }
            var mutableVol: Float32 = volume
            let size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectSetPropertyData(deviceID, &chAddr, 0, nil, size, &mutableVol) == noErr {
                anySet = true
            }
        }
        return anySet
    }

    private func getStringProperty(deviceID: AudioDeviceID, selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfStr: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let rc = withUnsafeMutablePointer(to: &cfStr) { ptr in
            AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, ptr)
        }
        guard rc == noErr, let value = cfStr?.takeRetainedValue() else { return nil }
        return value as String
    }

    private func getUInt32Property(deviceID: AudioDeviceID, selector: AudioObjectPropertySelector) -> UInt32? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var val: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &val) == noErr else {
            return nil
        }
        return val
    }
}
