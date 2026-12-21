// Combine's `Record`: a publisher that replays a fixed list of values and then a completion to
// each subscriber, built from a `Recording` written up front.
import WebFoundation

/// A publisher that allows for recording a series of inputs and a completion, for later
/// playback to each subscriber.
public struct Record<Output, Failure: Error>: Publisher {
    /// The recorded output and completion.
    public let recording: Recording

    /// Creates a publisher to interactively record a series of outputs and a completion.
    public init(record: (inout Recording) -> Void) {
        var recording = Recording()
        record(&recording)
        self.recording = recording
    }

    /// Creates a record publisher from an existing recording.
    public init(recording: Recording) {
        self.recording = recording
    }

    /// Creates a record publisher to publish the provided output, followed by the completion.
    public init(output: [Output], completion: Subscribers.Completion<Failure>) {
        self.recording = Recording(output: output, completion: completion)
    }

    @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                      _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
        let cancelled = _State(false)
        let cancellable = AnyCancellable { cancelled.value = true }
        for value in recording.output {
            guard !cancelled.value else { return cancellable }
            receive(value)
        }
        if !cancelled.value { complete(recording.completion) }
        return cancellable
    }

    /// A recorded sequence of outputs, followed by a completion value.
    public struct Recording {
        public typealias Input = Output

        /// The output recorded so far.
        public private(set) var output: [Output]

        /// The completion recorded, `.finished` until one is received.
        public private(set) var completion: Subscribers.Completion<Failure>

        private var isComplete = false

        /// Creates a new, empty recording.
        public init() {
            output = []
            completion = .finished
        }

        /// Creates a recording with the given output and completion.
        public init(output: [Output], completion: Subscribers.Completion<Failure> = .finished) {
            self.output = output
            self.completion = completion
            isComplete = true
        }

        /// Adds an output value to the recording. Recording after the completion is a
        /// programming error, as in Combine.
        public mutating func receive(_ input: Input) {
            precondition(!isComplete, "Record.Recording received a value after its completion")
            output.append(input)
        }

        /// Adds a completion to the recording.
        public mutating func receive(completion: Subscribers.Completion<Failure>) {
            precondition(!isComplete, "Record.Recording received a second completion")
            self.completion = completion
            isComplete = true
        }
    }
}
