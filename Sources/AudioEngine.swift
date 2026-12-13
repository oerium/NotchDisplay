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
            let canVol = supportsVirtualVolume(deviceID: devID)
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

    /// Ana iş parçacığını kilitlemeden yalnızca CoreAudio sesini anında okur (DDC okuması arka planda yapılır).
    func getSystemVolumeInstant(for deviceID: AudioDeviceID) -> Float? {
        return getVirtualMainVolume(deviceID: deviceID)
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

    @discardableResult
    func setVolume(_ volume: Float, for deviceID: AudioDeviceID) -> Bool {
        let clamped = max(0, min(1, volume))
        if setVirtualMainVolume(clamped, deviceID: deviceID) {
            if clamped > 0.001 {
                _ = setMute(false, for: deviceID)
            }
            return true
        }
        if DDCController.shared.hasExternalDDC {
            let raw = UInt16((Double(clamped) * 100.0).rounded())
            DDCController.shared.writeVCPCoalesced(DDCController.vcpAudioVolume, value: raw, externalIndex: 0)
            return true
        }
        return false
    }

    func isMuted(for deviceID: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return false }
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &muted) == noErr else {
            return false
        }
        return muted != 0
    }

    @discardableResult
    func setMute(_ muted: Bool, for deviceID: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &address) {
            var value: UInt32 = muted ? 1 : 0
            let size = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &value) == noErr {
                return true
            }
        }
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
