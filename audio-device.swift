import AppKit
import CoreAudio
import Foundation

func property<T>(_ device: AudioObjectID, _ selector: AudioObjectPropertySelector, _ initial: T) -> T? {
    var address = AudioObjectPropertyAddress(
        mSelector: selector,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
    )
    var result = initial
    var size = UInt32(MemoryLayout<T>.size)
    let status = withUnsafeMutablePointer(to: &result) {
        AudioObjectGetPropertyData(device, &address, 0, nil, &size, UnsafeMutableRawPointer($0))
    }
    guard status == noErr else {
        return nil
    }
    return result
}

func outputDevice(named name: String) -> (AudioObjectID, String)? {
    var address = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDevices,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
    )
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr else {
        return nil
    }
    var devices = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &devices) == noErr else {
        return nil
    }
    let matches = devices.compactMap { device -> (AudioObjectID, String)? in
        guard let deviceName = property(device, kAudioObjectPropertyName, "" as CFString),
              deviceName as String == name,
              let uid = property(device, kAudioDevicePropertyDeviceUID, "" as CFString) else { return nil }
        var streams = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var streamSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &streams, 0, nil, &streamSize) == noErr,
              streamSize > 0 else { return nil }
        return (device, uid as String)
    }
    return matches.count == 1 ? matches[0] : nil
}

guard CommandLine.arguments.count >= 3,
      let (id, uid) = outputDevice(named: CommandLine.arguments[2]) else {
    fputs("agent-notify: audio device is unavailable or ambiguous\n", stderr)
    exit(1)
}

switch CommandLine.arguments[1] {
case "lookup":
    print(id)
case "play":
    guard CommandLine.arguments.count == 4,
          let sound = NSSound(contentsOfFile: CommandLine.arguments[3], byReference: true) else {
        fputs("agent-notify: could not open notification sound\n", stderr)
        exit(1)
    }
    sound.playbackDeviceIdentifier = uid
    guard sound.play() else {
        fputs("agent-notify: could not play on the selected audio device\n", stderr)
        exit(1)
    }
    RunLoop.current.run(until: Date(timeIntervalSinceNow: sound.duration + 0.1))
default:
    exit(1)
}
