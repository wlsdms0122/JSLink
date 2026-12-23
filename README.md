# JSLink

JSLink gives communication between two ends one shape, which can be used and stacked without knowing what it runs over.

That shape is a `Link`: it sends one message at a time and receives a stream of them. A layer takes a link and is a link again, so layers stack by composition, and code written against a link does not change when a layer is added beneath it.

```
end          Channel, or a call made of a link
layer        protocol         Link<Reliable<Body>> -> Link<Body>
             representation   Link<Data>           -> Link<Message>    CodecLink
             encryption       Link<Data>           -> Link<Data>
bottom       Transport        medium               -> Link<Data>
```

JSLink says nothing of its own on the wire. Over a transport and a `CodecLink`, the bytes handed to the medium are exactly what the codec encoded, so the peer does not have to know JSLink. Acknowledgement, retransmission, heartbeats and calls are agreements between two ends, and belong to whoever defines them.

JSLink requires iOS 17 or macOS 15.

## The thinnest stack

A `Transport` binds a medium. It carries whole messages, so a medium that is a stream of bytes is cut into messages inside it.

```swift
import Foundation
import JSLink

/// Bytes that arrive before `receive()` stay in the pipe. After that at most 256
/// unread chunks are kept, and one more ends the link with `PipeError.overflow`.
actor PipeTransport: Transport {
    private let input: FileHandle
    private let output: FileHandle
    
    init(input: FileHandle, output: FileHandle) {
        self.input = input
        self.output = output
        
        // A write to a closed pipe throws instead of ending the process.
        _ = fcntl(output.fileDescriptor, F_SETNOSIGPIPE, 1)
    }
    
    func send(_ message: Data) async throws {
        let length = withUnsafeBytes(of: UInt32(message.count).bigEndian) { Data($0) }
        try output.write(contentsOf: length + message)
    }
    
    nonisolated func receive() async throws -> AsyncThrowingStream<Data, any Error> {
        let input = input
        let chunks = AsyncThrowingStream<Data, any Error>(bufferingPolicy: .bufferingOldest(256)) { continuation in
            input.readabilityHandler = { handle in
                let chunk = handle.availableData
                
                if chunk.isEmpty {
                    continuation.finish()
                } else if case .dropped = continuation.yield(chunk) {
                    continuation.finish(throwing: PipeError.overflow)
                }
            }
            continuation.onTermination = { _ in input.readabilityHandler = nil }
        }
        
        return AsyncThrowingStream(pulling: FrameSequence(chunks: chunks))
    }
}
```

`FrameSequence` cuts the chunks into messages; see [the example](Tests/JSLinkTests/Example/FrameSequence.swift).

`CodecLink` turns a link of bytes into a link of values.

```swift
struct Note: Codable, Sendable {
    let text: String
}

let link = CodecLink(Note.self, over: transport, codec: .json())

try await link.send(Note(text: "hello"))

for try await note in try await link.receive() {
    print(note.text)
}
```

The stream tells how the link ended: it finishes on graceful closure and throws when the link died. A message that cannot be decoded ends the link too, unless `unreadable` gives a value for it.

## Stacking layers

A layer is a type that takes a link and conforms to `Link`, so its name does not tell what lies beneath. `AsyncThrowingStream(pulling:)` adopts the sequence beneath on demand, with no task and no buffer in between, and ends when that sequence ends.

```swift
import CryptoKit
import Foundation
import JSLink

/// Encrypts each message on its own. It does not notice replayed or dropped messages.
struct SealLink: Link {
    let lower: any Link<Data>
    let key: SymmetricKey
    
    func send(_ message: Data) async throws {
        try await lower.send(ChaChaPoly.seal(message, using: key).combined)
    }
    
    func receive() async throws -> AsyncThrowingStream<Data, any Error> {
        let key = key
        let messages = try await lower.receive().map { message in
            try ChaChaPoly.open(ChaChaPoly.SealedBox(combined: message), using: key)
        }
        
        return AsyncThrowingStream(pulling: messages)
    }
}
```

A `Channel` gathers many links into one place to read. It is where stacking stops: each member brings its own stack.

```swift
let channel = Channel<Note>()

for (id, transport) in transports {
    let sealed = SealLink(lower: transport, key: key)
    try await channel.attach(CodecLink(over: sealed, codec: .json()), as: id)
}

for await (id, note) in try await channel.receive() {
    do {
        try await channel.send(Note(text: note.text.uppercased()), to: id)
    } catch {
        print("\(id) was not answered: \(error)")
    }
}
```

A member may have ended by the time its message is answered. That is the end of the member, not of the channel, so the loop goes on for the others.

`attach` returns a task that ends with its member, so whoever attached a link learns how it ended. The channel holds at most one unread message per member and does not pull a member further until that message is read.

## Writing a layer that reads by itself

A layer that needs to receive in order to keep its promise, such as one that waits for an acknowledgement in `send`, cannot only pull: nobody would read the acknowledgement while the layer above waits. Such a layer runs a task that reads, and takes on duties of its own.

- When the stream above is released, cancel the task, so that the bottom learns that nobody reads.
- When its buffer is full, do not stop reading to wait for room. End the link with an error, or agree on a window with the peer.
- When the link ends, fail whatever waits for the peer and every later `send`, because nobody reads the answer any more.

See [the example](Tests/JSLinkTests/Example/ReliableLink.swift).

The examples on this page, the linked ones included, are built and run by [the tests beside them](Tests/JSLinkTests/Example).
