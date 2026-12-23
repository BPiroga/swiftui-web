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

// MARK: Coding

private enum _CompletionKeys: String, CodingKey { case success, error }
private enum _RecordingKeys: String, CodingKey { case output, completion }
private enum _RecordKeys: String, CodingKey { case recording }

extension Subscribers.Completion: Encodable where Failure: Encodable {
    /// Writes whether the publisher finished and, for a failure, its error.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: _CompletionKeys.self)
        switch self {
        case .finished:
            try container.encode(true, forKey: .success)
        case .failure(let error):
            try container.encode(false, forKey: .success)
            try container.encode(error, forKey: .error)
        }
    }
}

extension Subscribers.Completion: Decodable where Failure: Decodable {
    /// Reads a completion written by `encode(to:)`.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: _CompletionKeys.self)
        if try container.decode(Bool.self, forKey: .success) {
            self = .finished
        } else {
            self = .failure(try container.decode(Failure.self, forKey: .error))
        }
    }
}

extension Record.Recording: Encodable where Output: Encodable, Failure: Encodable {
    /// Writes the recorded outputs and the completion.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: _RecordingKeys.self)
        try container.encode(output, forKey: .output)
        try container.encode(completion, forKey: .completion)
    }
}

extension Record.Recording: Decodable where Output: Decodable, Failure: Decodable {
    /// Reads a finished recording: its outputs and its completion.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: _RecordingKeys.self)
        self.init(output: try container.decode([Output].self, forKey: .output),
                  completion: try container.decode(Subscribers.Completion<Failure>.self, forKey: .completion))
    }
}

extension Record: Encodable where Output: Encodable, Failure: Encodable {
    /// Writes the recording the publisher replays.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: _RecordKeys.self)
        try container.encode(recording, forKey: .recording)
    }
}

extension Record: Decodable where Output: Decodable, Failure: Decodable {
    /// Reads a record publisher written by `encode(to:)`.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: _RecordKeys.self)
        self.init(recording: try container.decode(Recording.self, forKey: .recording))
    }
}
