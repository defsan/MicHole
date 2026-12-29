import Foundation
@main struct Tests {
    static func main() throws {
        let suite = "test.MicHole." + UUID().uuidString
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        let a = Endpoint(id: 10, uid: "wireless", name: "Headset")
        let b = Endpoint(id: 11, uid: "usb", name: "USB")
        let reconnected = Endpoint(id: 20, uid: a.uid, name: a.name)
        for direction in Direction.allCases {
            var writes = [UInt32]()
            let route = Route(direction, defaults: prefs) { d,device in
                assert(d == direction)
                writes.append(device.id)
                return true
            }
            route.update([a,b],current:b.id,now:0)
            assert(route.preferred == nil && writes.isEmpty)
            route.choose(a.uid,now:1)
            route.update([a,b],current:a.id,now:2)
            assert(writes == [10] && route.preferred == nil)
            route.lock(a)
            assert(Route(direction,defaults:prefs).preferred == a.uid)
            route.update([a,b],current:b.id,now:3)
            route.update([a,b],current:a.id,now:4)
            assert(writes == [10,10])
            route.update([b],current:b.id,now:5)
            assert(writes.count == 2 && route.message.contains("Waiting"))
            route.update([b,reconnected],current:b.id,now:6)
            route.update([b,reconnected],current:reconnected.id,now:7)
            assert(writes == [10,10,20] && route.message.isEmpty)
            route.choose(b.uid,now:8)
            assert(route.preferred == b.uid && writes.last == b.id)
            route.lock(nil)
            route.update([b,reconnected],current:reconnected.id,now:9)
            assert(route.preferred == nil && writes.count == 4)
        }
        print("Input and output routing tests passed")
        var pair = DoublePress()
        let pods = ["00-11-22-33-44-55:output"]
        let signal = DoublePress.prefix + "00:11:22:33:44:55"
        assert(!pair.receive(nil,devices:pods,at:0))
        assert(!pair.receive(signal,devices:pods,at:3))
        assert(!pair.receive(nil,devices:pods,at:5))
        assert(pair.receive(signal,devices:pods,at:5.1))
        assert(!pair.receive(signal,devices:pods,at:6))
        assert(pair.receive(nil,devices:pods,at:6.1))
        assert(!pair.receive(signal,devices:[],at:7))
        assert(!pair.receive(nil,devices:pods,at:7.1))
        var hangup = Hangup()
        let end = Hangup.prefix + "00:11:22:33:44:55"
        assert(!hangup.accept(signal,devices:pods,at:0))
        assert(!hangup.accept(end,devices:[],at:1))
        assert(hangup.accept(end,devices:pods,at:2))
        assert(!hangup.accept(end,devices:pods,at:2.2))
        assert(hangup.accept(end,devices:pods,at:5))
        print("Double press pairing and hangup tests passed")
        var retry = StopAttempt(at:0)
        assert(retry.decide(at:0.1,siri:false,input:true,button:true) == .wait)
        assert(retry.decide(at:1,siri:true,input:false,button:false) == .wait)
        assert(retry.decide(at:5,siri:true,input:true,button:true) == .wait)
        assert(retry.decide(at:6,siri:false,input:true,button:false) == .wait)
        assert(retry.decide(at:7,siri:false,input:false,button:true) == .wait)
        assert(retry.decide(at:8,siri:false,input:true,button:true) == .press)
        assert(retry.decide(at:9,siri:false,input:true,button:true) == .wait)
        assert(retry.decide(at:10,siri:false,input:true,button:true) == .press)
        assert(retry.decide(at:11,siri:false,input:nil,button:false) == .wait)
        assert(retry.decide(at:12,siri:false,input:false,button:false) == .wait)
        assert(retry.decide(at:13,siri:false,input:false,button:false) == .ended)
        assert(retry.decide(at:14,siri:false,input:true,button:true) == .timeout)
        print("Siri delay, retry and hangup verification tests passed")
        var press = Press()
        let tap = Press.gesture + " 1"
        let error = Press.failure + " Error"
        assert(!press.accept(error, at: 0, device: 8))
        assert(!press.accept(tap, at: 1, device: 8))
        assert(press.accept(error, at: 1.01, device: 8))
        assert(!press.accept(error, at: 1.02, device: 8))
        assert(!press.accept(tap, at: 1.03, device: 8))
        assert(!press.accept(error, at: 1.04, device: 8))
        assert(!press.accept(tap, at: 2, device: 8))
        assert(!press.accept(error, at: 2.01, device: 9))
        assert(!press.accept(tap, at: 3, device: 8))
        assert(!press.accept(error, at: 5, device: 8))
        print("Press tests passed")
        if CommandLine.arguments.contains("--device"), let mic = Input.current {
            print(mic.name, mic.muted as Any)
            guard mic.muted == false, mic.name.contains("AirPods") else { return }
            defer {
                print("Restore", mic.write(false))
                Thread.sleep(forTimeInterval: 0.25)
                print("Final muted", mic.muted as Any)
            }
            print("Mute",mic.write(true))
            Thread.sleep(forTimeInterval: 0.22)
            print("Muted",mic.muted as Any)
        }
    }
}
