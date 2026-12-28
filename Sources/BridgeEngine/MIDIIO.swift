import BridgeCore
import CoreMIDI
import Foundation

public struct Endpoint {
    public let ref: MIDIEndpointRef
    public let name: String
    public let uniqueID: Int32
}

/// Dunne laag over CoreMIDI: virtuele poort "BCF Bridge" plus de echte BCF2000-poorten.
/// Alle callbacks komen terug op `queue`.
public final class MIDIIO {
    public static let virtualName = "BCF Bridge"

    let queue: DispatchQueue
    private var client = MIDIClientRef()
    private var inPort = MIDIPortRef()
    private var outPort = MIDIPortRef()
    private var virtualSource = MIDIEndpointRef()
    private var virtualDest = MIDIEndpointRef()

    private(set) var bcfIn: Endpoint?
    private(set) var bcfOut: Endpoint?

    var onBCFBytes: ([UInt8]) -> Void = { _ in }
    var onLogicBytes: ([UInt8]) -> Void = { _ in }
    var onSetupChanged: () -> Void = {}

    init(queue: DispatchQueue) { self.queue = queue }

    func start() throws {
        // Twee bridges tegelijk geeft twee poorten met dezelfde naam en verwarring in Logic
        if Self.sources().contains(where: { $0.name == Self.virtualName }) {
            throw NSError(domain: "BCFBridge", code: 1, userInfo: [NSLocalizedDescriptionKey:
                tr("BCF Bridge is already running (in Terminal or as an app). Quit that one first.", "Er draait al een BCF Bridge (in Terminal of als app). Stop die eerst.")])
        }
        try check(MIDIClientCreateWithBlock("BCF Bridge" as CFString, &client) { [weak self] notif in
            guard let self else { return }
            if notif.pointee.messageID == .msgSetupChanged {
                self.queue.async { self.onSetupChanged() }
            }
        }, "create MIDI client")

        try check(MIDIInputPortCreateWithBlock(client, "BCF in" as CFString, &inPort) { [weak self] list, _ in
            guard let self else { return }
            let bytes = Self.bytes(from: list)
            self.queue.async { self.onBCFBytes(bytes) }
        }, "create input port")

        try check(MIDIOutputPortCreate(client, "BCF out" as CFString, &outPort), "create output port")

        // Logic leest van deze source en schrijft naar deze destination
        try check(MIDISourceCreate(client, Self.virtualName as CFString, &virtualSource), "create virtual source")
        try check(MIDIDestinationCreateWithBlock(client, Self.virtualName as CFString, &virtualDest) { [weak self] list, _ in
            guard let self else { return }
            let bytes = Self.bytes(from: list)
            self.queue.async { self.onLogicBytes(bytes) }
        }, "create virtual destination")

        // Vaste ID's zodat Logic de poort na een herstart herkent
        MIDIObjectSetIntegerProperty(virtualSource, kMIDIPropertyUniqueID, 0x4243_4601)
        MIDIObjectSetIntegerProperty(virtualDest, kMIDIPropertyUniqueID, 0x4243_4602)
    }

    func stop() {
        MIDIEndpointDispose(virtualSource)
        MIDIEndpointDispose(virtualDest)
        MIDIClientDispose(client)
    }

    // MARK: Poorten zoeken

    static func name(of obj: MIDIObjectRef) -> String {
        var cf: Unmanaged<CFString>?
        if MIDIObjectGetStringProperty(obj, kMIDIPropertyDisplayName, &cf) == noErr, let s = cf?.takeRetainedValue() {
            return s as String
        }
        if MIDIObjectGetStringProperty(obj, kMIDIPropertyName, &cf) == noErr, let s = cf?.takeRetainedValue() {
            return s as String
        }
        return "(unnamed)"
    }

    static func uid(of obj: MIDIObjectRef) -> Int32 {
        var v: Int32 = 0
        MIDIObjectGetIntegerProperty(obj, kMIDIPropertyUniqueID, &v)
        return v
    }

    public static func sources() -> [Endpoint] {
        (0..<MIDIGetNumberOfSources()).map { i in
            let e = MIDIGetSource(i)
            return Endpoint(ref: e, name: name(of: e), uniqueID: uid(of: e))
        }
    }

    public static func destinations() -> [Endpoint] {
        (0..<MIDIGetNumberOfDestinations()).map { i in
            let e = MIDIGetDestination(i)
            return Endpoint(ref: e, name: name(of: e), uniqueID: uid(of: e))
        }
    }

    static let bridgeModelName = "BCF2000 Bridge"

    /// Logic recognises the BCF2000 by its model name "BCF2000" and adds it as a control surface on
    /// every launch. With another model name Logic leaves it alone. Only the name in CoreMIDI changes,
    /// not the BCF2000 itself. Returns true when something was changed.
    static func setBCFModelHidden(_ hidden: Bool) -> Bool {
        let from = hidden ? "BCF2000" : bridgeModelName
        let to = hidden ? bridgeModelName : "BCF2000"
        func str(_ o: MIDIObjectRef, _ k: CFString) -> String {
            var cf: Unmanaged<CFString>?
            guard MIDIObjectGetStringProperty(o, k, &cf) == noErr, let s = cf?.takeRetainedValue() else { return "" }
            return s as String
        }
        var changed = false
        for i in 0..<MIDIGetNumberOfDevices() {
            let d = MIDIGetDevice(i)
            if str(d, kMIDIPropertyManufacturer).uppercased() == "BEHRINGER", str(d, kMIDIPropertyModel) == from,
               MIDIObjectSetStringProperty(d, kMIDIPropertyModel, to as CFString) == noErr {
                changed = true
            }
        }
        return changed
    }

    /// Koppelt (opnieuw) aan de BCF2000. Geeft true terug als er iets veranderd is.
    @discardableResult
    func connectBCF(inPort chosenIn: String?, outPort chosenOut: String?, inMatch: String, outMatch: String) -> Bool {
        var changed = false
        // A port chosen by the user must match exactly; automatic looks for part of the name
        func fits(_ name: String, _ chosen: String?, _ match: String) -> Bool {
            if let chosen { return name == chosen }
            return name.localizedCaseInsensitiveContains(match)
        }
        let srcs = Self.sources().filter { $0.name != Self.virtualName }
        let dsts = Self.destinations().filter { $0.name != Self.virtualName }

        // Losgekoppelde poorten vergeten
        if let cur = bcfIn, !srcs.contains(where: { $0.uniqueID == cur.uniqueID }) {
            bcfIn = nil; changed = true
        }
        if let cur = bcfOut, !dsts.contains(where: { $0.uniqueID == cur.uniqueID }) {
            bcfOut = nil; changed = true
        }

        // Andere poort gekozen: de oude loslaten
        if let cur = bcfIn, !fits(cur.name, chosenIn, inMatch) {
            MIDIPortDisconnectSource(inPort, cur.ref)
            bcfIn = nil; changed = true
        }
        if let cur = bcfOut, !fits(cur.name, chosenOut, outMatch) {
            bcfOut = nil; changed = true
        }

        if bcfIn == nil, let s = srcs.first(where: { fits($0.name, chosenIn, inMatch) }) {
            if MIDIPortConnectSource(inPort, s.ref, nil) == noErr {
                bcfIn = s; changed = true
            }
        }
        if bcfOut == nil, let d = dsts.first(where: { fits($0.name, chosenOut, outMatch) }) {
            bcfOut = d; changed = true
        }
        return changed
    }

    // MARK: Versturen

    /// How messages go to the BCF2000: the classic packet list API or the newer event list API
    /// (Universal MIDI Packets, MIDI 1.0 protocol). SysEx always uses the classic API.
    var useEventList = false

    @discardableResult
    func sendToBCF(_ bytes: [UInt8], eventList: Bool? = nil) -> OSStatus {
        guard let d = bcfOut else { return -1 }
        if eventList ?? useEventList, let word = Self.umpWord(bytes) {
            var list = MIDIEventList()
            let pkt = MIDIEventListInit(&list, ._1_0)
            var w = word
            guard MIDIEventListAdd(&list, MemoryLayout<MIDIEventList>.size, pkt, 0, 1, &w) != nil else { return -2 }
            return MIDISendEventList(outPort, d.ref, &list)
        }
        var status: OSStatus = noErr
        withPacketList(bytes) { status = MIDISend(outPort, d.ref, $0) }
        return status
    }

    /// One MIDI 1.0 channel voice message as a 32-bit Universal MIDI Packet (group 0), or nil.
    static func umpWord(_ m: [UInt8]) -> UInt32? {
        guard let s = m.first, s >= 0x80, s < 0xF0 else { return nil }
        let kind = s & 0xF0
        let len = (kind == 0xC0 || kind == 0xD0) ? 2 : 3
        guard m.count == len else { return nil }
        let d1 = UInt32(m[1] & 0x7F), d2 = len == 3 ? UInt32(m[2] & 0x7F) : 0
        return 0x2000_0000 | UInt32(s) << 16 | d1 << 8 | d2
    }

    /// Technical details of an endpoint for the log: offline flag, MIDI protocol, driver, device.
    static func describe(_ e: MIDIEndpointRef) -> String {
        var offline: Int32 = 0, proto: Int32 = 0
        MIDIObjectGetIntegerProperty(e, kMIDIPropertyOffline, &offline)
        let hasProto = MIDIObjectGetIntegerProperty(e, kMIDIPropertyProtocolID, &proto) == noErr
        var cf: Unmanaged<CFString>?
        var driver = "-"
        if MIDIObjectGetStringProperty(e, kMIDIPropertyDriverOwner, &cf) == noErr, let s = cf?.takeRetainedValue() { driver = s as String }
        var entity = MIDIEntityRef(), device = MIDIDeviceRef()
        var deviceText = "-"
        if MIDIEndpointGetEntity(e, &entity) == noErr, MIDIEntityGetDevice(entity, &device) == noErr {
            var model: Unmanaged<CFString>?
            let m = MIDIObjectGetStringProperty(device, kMIDIPropertyModel, &model) == noErr ? (model?.takeRetainedValue() as String? ?? "") : ""
            deviceText = "\(name(of: device)) (model \(m))"
        }
        return "offline=\(offline != 0 ? "yes" : "no"), protocol=\(hasProto ? (proto == 2 ? "MIDI 2.0" : "MIDI 1.0") : "-"), driver=\(driver), device=\(deviceText)"
    }

    func sendToLogic(_ bytes: [UInt8]) {
        withPacketList(bytes) { MIDIReceived(virtualSource, $0) }
    }

    private func withPacketList(_ bytes: [UInt8], _ body: (UnsafePointer<MIDIPacketList>) -> Void) {
        let size = 1024 + bytes.count
        let raw = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 8)
        defer { raw.deallocate() }
        let list = raw.bindMemory(to: MIDIPacketList.self, capacity: 1)
        let pkt = MIDIPacketListInit(list)
        _ = MIDIPacketListAdd(list, size, pkt, 0, bytes.count, bytes)
        body(UnsafePointer(list))
    }

    // MARK: Ontvangen

    static func bytes(from list: UnsafePointer<MIDIPacketList>) -> [UInt8] {
        var out: [UInt8] = []
        let dataOffset = MemoryLayout<MIDIPacket>.offset(of: \MIDIPacket.data)!
        for packet in list.unsafeSequence() {
            let len = Int(packet.pointee.length)
            let base = UnsafeRawPointer(packet).advanced(by: dataOffset)
            out.append(contentsOf: UnsafeRawBufferPointer(start: base, count: len))
        }
        return out
    }

    private func check(_ status: OSStatus, _ what: String) throws {
        if status != noErr {
            throw NSError(domain: "BCFBridge", code: Int(status),
                          userInfo: [NSLocalizedDescriptionKey: "\(what) failed (OSStatus \(status))"])
        }
    }
}
