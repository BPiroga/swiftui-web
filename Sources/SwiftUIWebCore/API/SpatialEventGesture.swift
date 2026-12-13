// SpatialEventGesture (iOS 18): a gesture that reports every spatial event under it as a
// collection, one event per touch, pointer or pencil contact, with its phase, location, time
// and modifier keys. A page delivers one pointer at a time to a gesture, so a collection here
// holds that one contact; its kind is `.touch`, which is what an iOS app sees from a finger
// (decision 0021: the device a page can't tell apart is approximated). `inputDevicePose` is
// always nil, because a page gets no stylus altitude or azimuth through the press events.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// The spatial events active under a `SpatialEventGesture`, one for each contact.
public struct SpatialEventCollection: Collection, Equatable, Sendable {
    /// One contact: a touch, a pointer or a pencil.
    public struct Event: Identifiable, Hashable, Sendable {
        /// A contact's identity, the same for every event of one contact.
        public struct ID: Hashable, Sendable {
            let value: Int
        }

        /// What made the contact.
        public enum Kind: Hashable, Sendable {
            case touch
            case pointer
            case pencil
        }

        /// Where a contact is in its life.
        public enum Phase: Hashable, Sendable {
            case active
            case ended
            case cancelled
        }

        /// A stylus's tilt and direction.
        public struct InputDevicePose: Hashable, Sendable {
            public var altitude: Angle
            public var azimuth: Angle
        }

        public var id: ID
        /// When the event happened, in seconds.
        public var timestamp: TimeInterval
        public var kind: Kind
        /// The contact's location in the gesture's coordinate space.
        public var location: CGPoint
        public var phase: Phase
        public var modifierKeys: EventModifiers
        public var inputDevicePose: InputDevicePose?

        init(id: ID, timestamp: TimeInterval, kind: Kind, location: CGPoint, phase: Phase, modifierKeys: EventModifiers, inputDevicePose: InputDevicePose? = nil) {
            self.id = id
            self.timestamp = timestamp
            self.kind = kind
            self.location = location
            self.phase = phase
            self.modifierKeys = modifierKeys
            self.inputDevicePose = inputDevicePose
        }
    }

    /// A position in the collection.
    public struct Index: Comparable, Hashable, Sendable {
        let offset: Int

        public static func < (lhs: Index, rhs: Index) -> Bool { lhs.offset < rhs.offset }
    }

    /// Walks the collection's events in order.
    public struct Iterator: IteratorProtocol, Sendable {
        public typealias Element = SpatialEventCollection.Event
        private let events: [Event]
        private var offset = 0

        init(_ events: [Event]) { self.events = events }

        public mutating func next() -> Event? {
            guard offset < events.count else { return nil }
            defer { offset += 1 }
            return events[offset]
        }
    }

    public typealias Element = Event
    public typealias Indices = DefaultIndices<SpatialEventCollection>
    public typealias SubSequence = Slice<SpatialEventCollection>

    let events: [Event]

    init(_ events: [Event]) { self.events = events }

    public var startIndex: Index { Index(offset: 0) }
    public var endIndex: Index { Index(offset: events.count) }
    public func index(after i: Index) -> Index { Index(offset: i.offset + 1) }
    public subscript(position: Index) -> Event { events[position.offset] }
    /// The event with this ID, or nil when no event in the collection has it.
    public subscript(index: Event.ID) -> Event? {
        for event in events where event.id == index { return event }
        return nil
    }
    public func makeIterator() -> Iterator { Iterator(events) }
}

/// Reports the spatial events under a view as they change: every contact while it is active,
/// and the last events when they end.
public struct SpatialEventGesture: Gesture {
    public typealias Value = SpatialEventCollection
    public typealias Body = Never

    /// The coordinate space event locations are reported in.
    public let coordinateSpace: CoordinateSpace

    public init(coordinateSpace: CoordinateSpace = .local) {
        self.coordinateSpace = coordinateSpace
    }

    public init(coordinateSpace: some CoordinateSpaceProtocol) {
        self.init(coordinateSpace: coordinateSpace.coordinateSpace)
    }

    public var body: Never { fatalError() }
    @MainActor public func _makeRecognizer() -> _GestureRecognizer<Value> { SpatialEventRecognizer(global: coordinateSpace.isGlobal) }
}
