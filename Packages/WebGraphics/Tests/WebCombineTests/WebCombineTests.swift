// Decision 0021: Combine's publishers without Combine — values, completion and failure through
// the closure subscriptions, the subjects, Future, and the operators apps chain (map, filter,
// removeDuplicates, first, merge, combineLatest, catch, share, collect, zip, scan, prefix).
import Testing
#if canImport(Darwin)
// Only the names the decode and encode cases need: a whole `import Foundation` on Darwin also
// brings Combine's ObservableObject and Published, which clash with WebCombine's.
import struct Foundation.Data
import class Foundation.JSONDecoder
import class Foundation.JSONEncoder
#else
import WebFoundation
#endif
#if canImport(FoundationNetworking) && !os(WASI)
import FoundationNetworking
#endif
@testable import WebCombine

/// TCA's `ViewStore` passes `removeDuplicates(by:)` a plain, non-Sendable closure from
/// nonisolated code, as Apple's signature allows.
private func removingDuplicates<P: Publisher>(_ upstream: P, by isDuplicate: @escaping (P.Output, P.Output) -> Bool) -> _Pipe<P.Output, P.Failure> {
    upstream.removeDuplicates(by: isDuplicate)
}

@MainActor @Suite(.serialized) struct WebCombineTests {
    enum Failure: Error, Equatable { case bad }

    /// `Publishers.Concatenate` (and `append` / `prepend` of a publisher): the suffix is
    /// subscribed once the prefix finishes, and a failure in the prefix ends it.
    @Test func concatenateRunsTheSuffixAfterThePrefix() {
        var values: [Int] = []
        var completions: [String] = []
        let first = PassthroughSubject<Int, Failure>()
        let joined = Publishers.Concatenate(prefix: first, suffix: [3, 4].publisher.setFailureType(to: Failure.self))
        let a = joined.sink(receiveCompletion: { completions.append("\($0)") }, receiveValue: { values.append($0) })
        first.send(1)
        first.send(2)
        #expect(values == [1, 2] && completions.isEmpty)
        first.send(completion: .finished)
        #expect(values == [1, 2, 3, 4] && completions == ["finished"])
        a.cancel()

        values = []
        let b = Just(1).append(Just(2)).prepend(Just(0)).sink { values.append($0) }
        #expect(values == [0, 1, 2])
        b.cancel()

        completions = []
        let failing = PassthroughSubject<Int, Failure>()
        let c = failing.append(Just(9).setFailureType(to: Failure.self))
            .sink(receiveCompletion: { completions.append("\($0)") }, receiveValue: { values.append($0) })
        failing.send(completion: .failure(.bad))
        #expect(completions.count == 1 && completions.first?.hasPrefix("failure") == true)
        #expect(!values.contains(9))
        c.cancel()
    }

    @Test func justAndSubjectsDeliverValuesThenCompletion() {
        var values: [Int] = []
        var completions: [String] = []
        let just = Just(1).sink(receiveCompletion: { completions.append("\($0)") }, receiveValue: { values.append($0) })
        #expect(values == [1] && completions == ["finished"])
        just.cancel()

        let subject = PassthroughSubject<Int, Failure>()
        let a = subject.sink(receiveCompletion: { completions.append("\($0)") }, receiveValue: { values.append($0) })
        subject.send(2)
        subject.send(3)
        a.cancel()
        subject.send(4)                       // cancelled: not delivered
        #expect(values == [1, 2, 3])
        let b = subject.sink(receiveCompletion: { completions.append("\($0)") }, receiveValue: { values.append($0) })
        subject.send(completion: .failure(.bad))
        subject.send(5)                       // after completion: nothing
        #expect(values == [1, 2, 3] && completions == ["finished", "failure(WebCombineTests.WebCombineTests.Failure.bad)"])
        _ = subject.sink(receiveCompletion: { completions.append("late \($0)") }, receiveValue: { _ in })
        #expect(completions.last == "late failure(WebCombineTests.WebCombineTests.Failure.bad)")   // a late subscriber hears the completion
        b.cancel()

        let current = CurrentValueSubject<String, Never>("a")
        var seen: [String] = []
        let c = current.sink { seen.append($0) }
        current.value = "b"
        current.send("c")
        #expect(seen == ["a", "b", "c"] && current.value == "c")
        c.cancel()
    }

    @Test func publishedAndObjectWillChange() {
        final class Model: ObservableObject {
            @Published var count = 0
        }
        let model = Model()
        var changes = 0
        var values: [Int] = []
        let a = model.objectWillChange.sink { changes += 1 }
        let b = model.$count.sink { values.append($0) }
        model.count = 1
        model.count = 2
        #expect(changes == 2 && values == [0, 1, 2])   // the current value first, then each assigned value
        a.cancel(); b.cancel()
        var set = Set<AnyCancellable>()
        model.objectWillChange.sink { changes += 1 }.store(in: &set)
        model.count = 3
        set.removeAll()                            // deallocating the cancellable ends the subscription
        model.count = 4
        #expect(changes == 3)
    }

    /// Combine lets `@Published` sit in a class that is not an `ObservableObject`, as TCA's
    /// `Logger` does: the property stores and reads, and `$property` still publishes its values.
    @Test func publishedInAPlainClass() {
        final class Log {
            @Published var lines: [String] = []
        }
        let log = Log()
        var seen: [[String]] = []
        let s = log.$lines.sink { seen.append($0) }
        log.lines.append("a")
        log.lines = ["a", "b"]
        #expect(log.lines == ["a", "b"])
        #expect(seen == [[], ["a"], ["a", "b"]])
        s.cancel()
    }

    /// `$property` publishes only its own property's writes, each value as it is assigned and
    /// before the storage changes, as Combine's does (issue 576).
    @Test func publishedPublishesOnlyItsOwnWrites() {
        final class Pair {
            @Published var first = 0
            @Published var second = 0
        }
        let pair = Pair()
        var firsts: [Int] = []
        var storedWhenSent: [Int] = []
        let a = pair.$first.sink { firsts.append($0); storedWhenSent.append(pair.first) }
        pair.second = 1
        #expect(firsts == [0])
        pair.first = 1
        pair.first = 2
        #expect(firsts == [0, 1, 2] && storedWhenSent == [0, 0, 1] && pair.first == 2)
        a.cancel()
        pair.first = 3
        #expect(firsts == [0, 1, 2])

        final class Model: ObservableObject {
            @Published var name = ""
            @Published var count = 0
        }
        let model = Model()
        var names: [String] = []
        var changes = 0
        let b = model.$name.sink { names.append($0) }
        let c = model.objectWillChange.sink { changes += 1 }
        model.count = 5
        model.name = "x"
        #expect(names == ["", "x"] && changes == 2)
        b.cancel(); c.cancel()
    }

    @Test func transformingAndFilteringOperators() {
        let subject = PassthroughSubject<Int, Never>()
        var out: [String] = []
        var done = false
        let c = subject
            .filter { $0 % 2 == 0 }
            .map { $0 * 10 }
            .removeDuplicates()
            .map(String.init)
            .sink(receiveCompletion: { _ in done = true }, receiveValue: { out.append($0) })
        for n in [1, 2, 2, 3, 4, 4, 6] { subject.send(n) }
        subject.send(completion: .finished)
        #expect(out == ["20", "40", "60"] && done)
        c.cancel()

        var sizes: [Int] = []
        let sized = PassthroughSubject<Int, Never>()
        let d = removingDuplicates(sized, by: { abs($0) == abs($1) }).sink { sizes.append($0) }
        for n in [1, -1, 2, -2, -2, 3] { sized.send(n) }
        #expect(sizes == [1, 2, 3])
        d.cancel()

        var firsts: [Int] = []
        var firstDone = false
        let source = PassthroughSubject<Int, Never>()
        let f = source.first().sink(receiveCompletion: { _ in firstDone = true }, receiveValue: { firsts.append($0) })
        source.send(7); source.send(8)
        #expect(firsts == [7] && firstDone)
        f.cancel()

        var collected: [[Int]] = []
        let g = [1, 2, 3].publisher.scan(0, +).dropFirst().prefix(2).collect().sink { collected.append($0) }
        #expect(collected == [[3, 6]])
        g.cancel()

        var compacted: [Int] = []
        let h = ["1", "x", "3"].publisher.compactMap(Int.init).sink { compacted.append($0) }
        #expect(compacted == [1, 3])
        h.cancel()

        // Apple's operator type names, as TCA's `Effect.cancel(id:)` spells its return type.
        let typed: Publishers.CompactMap<Just<Int?>, Int> = Just<Int?>(nil).compactMap { $0 }
        var typedDone = false
        let t = typed.sink(receiveCompletion: { _ in typedDone = true }, receiveValue: { compacted.append($0) })
        #expect(typedDone && compacted == [1, 3])
        t.cancel()
        let mapped: Publishers.Map<Just<Int>, String> = Just(2).map(String.init)
        let filtered: Publishers.Filter<Publishers.Sequence<[Int], Never>> = [1, 2, 3].publisher.filter { $0 > 1 }
        let failing: Publishers.SetFailureType<Just<Int>, any Error> = Just(1).setFailureType(to: (any Error).self)
        var names: [String] = []
        let n = mapped.combineLatest(filtered.collect()).sink { names.append("\($0.0) \($0.1)") }
        #expect(names == ["2 [2, 3]"])
        n.cancel()
        _ = failing

        // EhPanda's `func genericRetry() -> Publishers.Retry<Self> { retry(3) }`: the name is the
        // pipe `retry` returns, which subscribes again after each failure.
        var attempts = 0
        let retried: Publishers.Retry<Deferred<AnyPublisher<Int, Failure>>> = Deferred { () -> AnyPublisher<Int, Failure> in
            attempts += 1
            return attempts < 3 ? Fail(error: .bad).eraseToAnyPublisher() : Just(attempts).setFailureType(to: Failure.self).eraseToAnyPublisher()
        }.retry(3)
        var retriedValues: [Int] = []
        let r = retried.sink(receiveCompletion: { _ in }, receiveValue: { retriedValues.append($0) })
        #expect(retriedValues == [3] && attempts == 3)
        r.cancel()
        let caught: Publishers.Catch<Fail<Int, Failure>, Just<Int>> = Fail<Int, Failure>(error: .bad).catch { _ in Just(0) }
        let unfailing: Publishers.AssertNoFailure<Just<Int>> = Just(1).assertNoFailure()
        let firstOne: Publishers.First<Just<Int>> = Just(1).first()
        let printed: Publishers.Print<Just<Int>> = Just(1).print()
        var others: [Int] = []
        let o = caught.merge(with: unfailing, firstOne, printed).sink { others.append($0) }
        #expect(others == [0, 1, 1, 1])
        o.cancel()

        var keyed: [Int] = []
        struct Item { var size: Int }
        let k = [Item(size: 4), Item(size: 5)].publisher.map(\.size).sink { keyed.append($0) }
        #expect(keyed == [4, 5])
        k.cancel()
    }

    @Test func combiningOperators() {
        let a = PassthroughSubject<Int, Never>(), b = PassthroughSubject<Int, Never>()
        var merged: [Int] = []
        var mergedDone = false
        let m = Publishers.Merge(a, b).sink(receiveCompletion: { _ in mergedDone = true }, receiveValue: { merged.append($0) })
        a.send(1); b.send(2); a.send(3)
        a.send(completion: .finished)
        #expect(!mergedDone)
        b.send(completion: .finished)
        #expect(merged == [1, 2, 3] && mergedDone)
        m.cancel()

        let x = CurrentValueSubject<String, Never>("x"), y = PassthroughSubject<Int, Never>()
        var latest: [String] = []
        let l = x.combineLatest(y) { "\($0)\($1)" }.sink { latest.append($0) }
        y.send(1); x.send("z"); y.send(2)
        #expect(latest == ["x1", "z1", "z2"])
        l.cancel()

        var zipped: [String] = []
        let p = PassthroughSubject<Int, Never>(), q = PassthroughSubject<String, Never>()
        let z = p.zip(q).map { "\($0)\($1)" }.sink { zipped.append($0) }
        p.send(1); p.send(2); q.send("a"); q.send("b"); q.send("c")
        #expect(zipped == ["1a", "2b"])
        z.cancel()

        var pre: [Int] = []
        let r = [3].publisher.prepend(1, 2).append(4).sink { pre.append($0) }
        #expect(pre == [1, 2, 3, 4])
        r.cancel()
    }

    /// Dime builds a status from `Publishers.CombineLatest3` over three `@Published` values.
    @Test func combiningThreeAndFourPublishers() {
        let a = CurrentValueSubject<Int, Never>(1), b = PassthroughSubject<String, Never>(), c = CurrentValueSubject<Bool, Never>(false)
        var three: [String] = []
        let l3 = Publishers.CombineLatest3(a, b, c).sink { three.append("\($0)\($1)\($2)") }
        b.send("x"); c.send(true); a.send(2)
        #expect(three == ["1xfalse", "1xtrue", "2xtrue"])
        l3.cancel()

        let d = CurrentValueSubject<Int, Never>(9)
        var four: [Int] = []
        let l4 = a.combineLatest(c, d, CurrentValueSubject<Int, Never>(100)) { x, y, z, w in x + (y ? 10 : 0) + z + w }.sink { four.append($0) }
        d.send(0)
        #expect(four == [121, 112])
        l4.cancel()

        var done = false
        let p = PassthroughSubject<Int, Never>(), q = PassthroughSubject<Int, Never>(), r = PassthroughSubject<Int, Never>()
        var latest: [Int] = []
        let l = p.combineLatest(q, r) { $0 + $1 + $2 }.sink(receiveCompletion: { _ in done = true }, receiveValue: { latest.append($0) })
        p.send(1); q.send(2); r.send(3); q.send(20)
        p.send(completion: .finished); q.send(completion: .finished)
        #expect(!done)
        r.send(completion: .finished)
        #expect(latest == [6, 24] && done)
        l.cancel()

        var zipped: [String] = []
        let u = PassthroughSubject<Int, Never>(), v = PassthroughSubject<String, Never>(), w = PassthroughSubject<Bool, Never>()
        let z = Publishers.Zip3(u, v, w).sink { zipped.append("\($0)\($1)\($2)") }
        u.send(1); u.send(2); v.send("a"); w.send(true); v.send("b"); w.send(false)
        #expect(zipped == ["1atrue", "2bfalse"])
        z.cancel()

        var merged: [Int] = []
        let m1 = PassthroughSubject<Int, Never>(), m2 = PassthroughSubject<Int, Never>(), m3 = PassthroughSubject<Int, Never>()
        let m = Publishers.Merge3(m1, m2, m3).sink { merged.append($0) }
        m3.send(3); m1.send(1); m2.send(2)
        #expect(merged == [3, 1, 2])
        m.cancel()
    }

    /// `Publishers.Merge5` through `Merge8` and the matching `merge(with:_:...)` overloads
    /// deliver every upstream's values as they arrive and finish once all have finished.
    @Test func mergingFiveToEightPublishers() {
        let subjects = (0..<8).map { _ in PassthroughSubject<Int, Never>() }
        var out: [Int] = []
        var finished = false
        let c = Publishers.Merge8(subjects[0], subjects[1], subjects[2], subjects[3],
                                  subjects[4], subjects[5], subjects[6], subjects[7])
            .sink(receiveCompletion: { _ in finished = true }, receiveValue: { out.append($0) })
        for i in [7, 0, 4, 2] { subjects[i].send(i) }
        #expect(out == [7, 0, 4, 2])
        for i in 0..<7 { subjects[i].send(completion: .finished) }
        #expect(!finished)
        subjects[7].send(completion: .finished)
        #expect(finished)
        c.cancel()

        var five: [Int] = []
        let p = (0..<5).map { _ in PassthroughSubject<Int, Never>() }
        let c5 = Publishers.Merge5(p[0], p[1], p[2], p[3], p[4]).sink { five.append($0) }
        p[4].send(40); p[0].send(0)
        #expect(five == [40, 0])
        c5.cancel()

        var six: [Int] = []
        let c6 = Publishers.Merge6(Just(1), Just(2), Just(3), Just(4), Just(5), Just(6)).sink { six.append($0) }
        #expect(six == [1, 2, 3, 4, 5, 6])
        c6.cancel()

        var seven: [Int] = []
        let c7 = Just(0).merge(with: Just(1), Just(2), Just(3), Just(4), Just(5), Just(6)).sink { seven.append($0) }
        #expect(seven == [0, 1, 2, 3, 4, 5, 6])
        c7.cancel()

        var viaOperator: [Int] = []
        let c8 = Just(0).merge(with: Just(1), Just(2), Just(3)).sink { viaOperator.append($0) }
        #expect(viaOperator == [0, 1, 2, 3])
        c8.cancel()
    }

    /// `Record` replays its recording to every subscriber: the outputs, then the completion.
    @Test func recordReplaysItsRecording() {
        let record = Record<Int, Failure> { recording in
            recording.receive(1)
            recording.receive(2)
            recording.receive(completion: .failure(.bad))
        }
        #expect(record.recording.output == [1, 2])
        for _ in 0..<2 {
            var out: [Int] = []
            var failed = false
            let c = record.sink(receiveCompletion: { if case .failure(.bad) = $0 { failed = true } },
                                receiveValue: { out.append($0) })
            #expect(out == [1, 2])
            #expect(failed)
            c.cancel()
        }

        var finished = false
        var values: [String] = []
        let c = Record<String, Never>(output: ["a", "b"], completion: .finished)
            .sink(receiveCompletion: { _ in finished = true }, receiveValue: { values.append($0) })
        #expect(values == ["a", "b"])
        #expect(finished)
        c.cancel()

        let empty = Record<Int, Never>.Recording()
        #expect(empty.output.isEmpty)
        var fromRecording: [Int] = []
        let c2 = Record(recording: Record<Int, Never>.Recording(output: [5])).sink { fromRecording.append($0) }
        #expect(fromRecording == [5])
        c2.cancel()
    }

    /// `Record`, its recording and completions encode and decode when their types do (#931).
    @Test func recordEncodesAndDecodes() throws {
        let record = Record<Int, RecordReplayError>(output: [1, 2], completion: .failure(.unavailable))
        let decoded = try JSONDecoder().decode(Record<Int, RecordReplayError>.self, from: try JSONEncoder().encode(record))
        #expect(decoded.recording.output == [1, 2])
        var failure: RecordReplayError?
        var replayed: [Int] = []
        let c = decoded.sink(receiveCompletion: { if case .failure(let e) = $0 { failure = e } },
                             receiveValue: { replayed.append($0) })
        #expect(replayed == [1, 2] && failure == .unavailable)
        c.cancel()

        let finished = Record<String, Never>(output: ["a"], completion: .finished)
        let back = try JSONDecoder().decode(Record<String, Never>.self, from: try JSONEncoder().encode(finished))
        #expect(back.recording.output == ["a"])
        if case .finished = back.recording.completion {} else { Issue.record("expected .finished") }
    }

    @Test func errorsFuturesAndSharing() {
        var out: [Int] = []
        var ends: [String] = []
        let failing = PassthroughSubject<Int, Failure>()
        let c = failing
            .tryMap { value -> Int in if value < 0 { throw Failure.bad }; return value }
            .catch { _ in Just(-1) }
            .sink(receiveCompletion: { ends.append("\($0)") }, receiveValue: { out.append($0) })
        failing.send(1); failing.send(-5); failing.send(2)
        #expect(out == [1, -1] && ends == ["finished"])
        c.cancel()

        var replaced: [Int] = []
        let d = Fail<Int, Failure>(error: .bad).replaceError(with: 9).sink { replaced.append($0) }
        #expect(replaced == [9])
        d.cancel()

        var mapped: [String] = []
        let e = Fail<Int, Failure>(error: .bad).mapError { _ in NSErrorLike(code: 3) }.sink(receiveCompletion: { mapped.append("\($0)") }, receiveValue: { _ in })
        #expect(mapped == ["failure(WebCombineTests.NSErrorLike(code: 3))"])
        e.cancel()

        // decode(type:decoder:) and encode(encoder:) (EasyCrypto's network client decodes its
        // responses this way): a value that does not decode ends the stream with the error.
        struct Coin: Codable, Equatable { let id: String }
        var coins: [Coin] = [], decodeEnds: [String] = []
        let data = PassthroughSubject<Data, Never>()
        let decoding = data.decode(type: Coin.self, decoder: JSONDecoder())
            .sink(receiveCompletion: { if case .failure = $0 { decodeEnds.append("failed") } else { decodeEnds.append("finished") } },
                  receiveValue: { coins.append($0) })
        data.send(Data(#"{"id":"bitcoin"}"#.utf8)); data.send(Data("[]".utf8)); data.send(Data(#"{"id":"late"}"#.utf8))
        #expect(coins == [Coin(id: "bitcoin")] && decodeEnds == ["failed"])
        decoding.cancel()
        var encoded: [String] = []
        let encoding = Just(Coin(id: "eth")).encode(encoder: JSONEncoder()).sink(receiveCompletion: { _ in }, receiveValue: { encoded.append(String(decoding: $0, as: UTF8.self)) })
        #expect(encoded == [#"{"id":"eth"}"#])
        encoding.cancel()

        var promise: Future<Int, Never>.Promise?
        let future = Future<Int, Never> { promise = $0 }
        var got: [Int] = []
        let f = future.sink { got.append($0) }
        promise?(.success(42))
        promise?(.success(43))                      // a future resolves once
        let g = future.sink { got.append($0) }      // a later subscriber gets the value
        #expect(got == [42, 42])
        f.cancel(); g.cancel()

        var upstreamSubscriptions = 0
        let shared = Deferred { () -> Just<Int> in upstreamSubscriptions += 1; return Just(5) }.share()
        var values: [Int] = []
        let s1 = shared.sink { values.append($0) }
        let s2 = shared.sink { values.append($0) }
        #expect(upstreamSubscriptions == 1 && values == [5])   // one upstream; Just finished before the second came
        s1.cancel(); s2.cancel()

        var erased: [Int] = []
        let any: AnyPublisher<Int, Never> = [1, 2].publisher.eraseToAnyPublisher()
        let h = any.sink { erased.append($0) }
        #expect(erased == [1, 2])
        h.cancel()
    }

    #if !canImport(Darwin)
    @Test func dataTaskPublisherFailsWithAURLError() async {
        let publisher = URLSession.shared.dataTaskPublisher(for: URL(string: "no-scheme")!)
        var cancellable: AnyCancellable?
        let failed: Bool = await withCheckedContinuation { done in
            cancellable = publisher._subscribe({ _ in done.resume(returning: false) }) { completion in
                if case .failure = completion { done.resume(returning: true) }
            }
        }
        #expect(failed)
        #expect(publisher.request.url?.absoluteString == "no-scheme")
        _ = cancellable
    }

    @Test func notificationCenterPublisherIsCombinesNamedType() {
        // Clendar keeps `NotificationCenter.Publisher` in a property; Combine's type also has a
        // public initializer.
        let center = NotificationCenter()
        let name = Notification.Name("AppEvents.didChange")
        let stored: NotificationCenter.Publisher = center.publisher(for: name)
        let built = NotificationCenter.Publisher(center: center, name: name)
        var received: [Notification.Name] = []
        let a = stored.sink { received.append($0.name) }
        let b = built.sink { received.append($0.name) }
        center.post(name: name, object: nil)
        center.post(name: Notification.Name("other"), object: nil)
        #expect(received == [name, name])
        #expect(stored.name == name && built.center === center && built.object == nil)
        a.cancel(); b.cancel()
    }
    #endif

    #if !canImport(Darwin)
    /// combine-schedulers' timer names a Darwin-only `Lock`; without Darwin, Combine declares one.
    @Test func lockForCombineSchedulersTimer() {
        let lock = Lock()
        lock.lock()
        #expect(!lock.tryLock())
        lock.unlock()
        #expect(lock.tryLock())
        lock.unlock()
        lock.cleanupLock()
    }
    #endif

    #if canImport(Glibc) || canImport(Musl)
    /// On Linux the lock keeps a second thread out until the first releases it (#584).
    @Test func lockKeepsASecondThreadWaitingUntilReleased() {
        let lock = Lock()
        let acquired = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        let secondIn = DispatchSemaphore(value: 0)
        let firstOut = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            lock.lock()
            acquired.signal()
            release.wait()
            lock.unlock()
            firstOut.signal()
        }
        acquired.wait()
        #expect(!lock.tryLock())
        DispatchQueue.global().async {
            lock.lock()
            secondIn.signal()
            lock.unlock()
        }
        #expect(secondIn.wait(timeout: .now() + .milliseconds(300)) == .timedOut)
        release.signal()
        #expect(secondIn.wait(timeout: .now() + .seconds(10)) == .success)
        #expect(firstOut.wait(timeout: .now() + .seconds(10)) == .success)
        #expect(lock.tryLock())
        lock.unlock()
    }
    #endif
}

struct NSErrorLike: Error { var code: Int }

private enum RecordReplayError: String, Error, Codable { case unavailable }
