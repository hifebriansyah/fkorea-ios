import Foundation
import Testing
@testable import Fkorea

private func read<T: Decodable>(_ type: T.Type, _ json: String) throws -> T { try JSONDecoder().decode(type, from: Data(json.utf8)) }

struct FkoreaTests {
    @Test func dramasSayWhatTheyAre() throws {
        let some = try read([Drama].self, #"[{"id":975,"title":"True Beauty","episodes":16,"status":"Completed","downloaded":1},{"id":2,"title":"B","episodes":0,"status":""},{"id":3,"title":"C","episodes":1}]"#)
        #expect(some.map(\.line) == ["Completed • 16 eps", "", "1 ep"])
        #expect(some[0].downloaded == 1)
    }

    @Test func episodesSayHowFarTheyAre() throws {
        func job(_ state: String, _ more: String = "") -> String { #"{"epId":1,"dramaId":1,"title":"A","number":1.0,"state":"\#(state)","error":"no video","size":205023262,"auto":false,"finishedAt":0\#(more)}"# }
        let detail = try read(Detail.self, """
        {"drama":{"id":1,"title":"A","description":"","status":"Completed","country":"South Korea","released":"2021-01-05T00:00:00","inList":true},"episodes":[
        {"id":11,"number":1.0,"sub":1,"job":\(job("done"))},
        {"id":12,"number":2.0,"sub":1,"job":\(job("downloading", #","done":10485760,"total":20971520,"speed":524288,"play":"/live/12/index.m3u8""#))},
        {"id":13,"number":3.0,"sub":1,"job":\(job("error"))},
        {"id":14,"number":4.0,"sub":1,"job":\(job("queued"))},
        {"id":15,"number":5.0,"sub":1,"job":\(job("cancelled"))},
        {"id":16,"number":5.5,"sub":1,"job":null}]}
        """)
        #expect(detail.drama.line == "South Korea • 2021 • Completed")
        #expect(detail.episodes.map(\.status.text) == ["Downloaded • 195.5 MB", "50% • 10.0 MB / 20.0 MB • 512 KB/s • Tap to play", "Error: no video", "Queued", "Tap to download", "Tap to download"])
        #expect(detail.episodes.map(\.label) == ["1", "2", "3", "4", "5", "5.5"])
        #expect(detail.episodes.map(\.playable) == [true, true, false, false, false, false])
        #expect(detail.missing == [13, 15, 16]) // not the ones on their way
        #expect(detail.latest == [16])
    }

    @Test func subtitlesAreRead() {
        let subs = Subtitles("WEBVTT\r\n\r\n1\r\n00:00:01.500 --> 00:00:03.000\r\n<i>One</i> &amp; two\r\n- three\r\n\r\n2\n01:00:02.000 --> 01:00:04.000 line:0\nLate\n\n3\n00:05.000 --> 00:06.000\n \n")
        #expect(subs.cues == [.init(start: 1.5, end: 3, text: "One & two\n- three"), .init(start: 3602, end: 3604, text: "Late")])
        #expect([1.4, 1.5, 3, 3603].map(subs.at) == ["", "One & two\n- three", "", "Late"])
        #expect(Subtitles("no subtitles").cues.isEmpty)
    }

    @Test func subtitlesInTheWantedLanguage() {
        #expect(Subtitles.wanted("id", from: ["en", "id"]) == "id")
        #expect(Subtitles.wanted("id", from: ["ar", "en"]) == "en")
        #expect(Subtitles.wanted("id", from: ["ar"]) == "ar")
        #expect(Subtitles.wanted("off", from: ["en"]) == "off")
        #expect(Subtitles.language("en") == "English")
    }

    @Test func labels() {
        #expect([0, 65.9, 3725, .nan].map(timeLabel) == ["0:00", "1:05", "1:02:05", "0:00"])
        #expect(Playback.rates.map(rateLabel) == ["1x", "1.25x", "1.5x", "2x", "0.75x"])
        #expect([0, 2048, 3_145_728].map(speedLabel) == ["", "2 KB/s", "3.0 MB/s"])
    }

    @Test func addresses() {
        #expect(serverAddress(" MF-asus.local/ ") == "http://mf-asus.local:3007")
        #expect(serverAddress("https://a.example") == "https://a.example")
        #expect(serverAddress("a b") == nil && serverAddress("a:99999") == nil)
        let api = Api(base: "http://h:1")
        #expect(api.video(29922).absoluteString == "http://h:1/video/29922")
        #expect(api.cover(975).absoluteString == "http://h:1/cover/975")
        #expect(Refused(404, Data(#"{"error":"Not here"}"#.utf8)).message == "Not here" && Refused(500).message == "The server answered 500")
    }

    @Test func remoteCodes() {
        #expect(["fkorea://remote/012345", " 012 345 ", "012-345"].map(Remote.code(in:)) == ["012345", "012345", "012345"])
        #expect(["12345", "https://a.example/123456", "fkorea://remote/1234567"].allSatisfy { Remote.code(in: $0) == nil })
    }

    @Test func remoteOrders() throws {
        func json(_ command: RemoteCommand) throws -> String {
            let coder = JSONEncoder()
            coder.outputFormatting = .sortedKeys
            return String(decoding: try coder.encode(RemoteOrder(code: "1", command: command)), as: UTF8.self)
        }
        #expect(try json(.toggle) == #"{"code":"1","do":"toggle"}"#)
        #expect(try json(.jump(-10)) == #"{"code":"1","do":"jump","value":-10}"#)
        #expect(try json(.subs) == #"{"code":"1","do":"subs"}"#)
        #expect(try json(.open(7, 3)) == #"{"code":"1","do":"open","ep":3,"id":7}"#)
    }

    @Test func remotePositionGoesOn() throws {
        let news = try read(RemoteNews.self, #"{"version":5,"online":true,"ageMs":2000,"state":{"id":7,"title":"A","ep":1.0,"subs":"English","playing":true,"time":10,"length":100,"rate":1.5}}"#)
        #expect(news.state?.position(after: 2) == 13)
        #expect(news.state?.position(after: 900) == 100)
        #expect(try read(RemoteNews.self, #"{"version":5,"online":false,"ageMs":0,"state":null}"#).state == nil)
    }
}
