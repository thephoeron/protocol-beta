# Input from strangers

A message from the network, or a file someone sent, may be made to do harm. This
page says what the library does about that, and what it can't do for you.

## What decoding guards against

- **Reading out of bounds.** Every length is checked against what is left of the
  message before anything is read or allocated. The library sets no optimization
  policy that turns checks off.
- **Large input.** `decode-message` reads at most 64 MiB unless you say
  otherwise, and refuses more before it reads any of it.
- **Deep nesting.** Messages may nest 100 levels deep. A decoder without a limit
  runs out of stack.
- **Many small pieces.** However a message is cut up, decoding it takes time in
  proportion to its size. [Maps](#what-is-left-to-you) with chosen keys are the exception.
- **Broken input.** Whatever the octets are, the result is a message or a
  [`decode-error`](conditions.md#decode-error) that says where the trouble is. The
  tests change valid messages at random to look for anything else.
- **Numbers made to be slow.** In JSON and in the text format, a number of more than
  1,000 digits is an error, and nobody multiplies `1e999999999` out. In JSON, an
  exponent of more than 3 digits [is an error](json.md#decode-json).

[`decode-json`](json.md#decode-json) and [`decode-text`](text-format.md#decode-text) have
the same guards as `decode-message`, and so do the functions that read
[streams](streams.md). Those use memory only for what has arrived, whatever a length
says.

```lisp
(defclass reading (message)
  ((sensor :accessor sensor :number 1 :field-type :string)
   (inner :accessor inner :number 2 :field-type reading))
  (:metaclass message-class))

;; A string that claims two billion octets
(handler-case (decode-message 'reading #(10 255 255 255 255 7 97))
  (truncated-input (condition) (decode-error-position condition)))
=> 6

;; Three levels of nesting where two are allowed
(handler-case (decode-message 'reading #(18 4 18 2 18 0) :max-depth 2)
  (limit-exceeded (condition) (limit-exceeded-kind condition)))
=> :depth
```

## What is left to you

- **Choose a smaller `max-size`.** A message takes more memory than its octets, since
  a message inside another takes as few as two and becomes an object with room for
  every field of its class. On SBCL, input made for the purpose took 22 times its
  size with a class of one field, and 258 times with one of 153. JSON is read as a
  whole before the message is made, and an array of empty arrays took 190 times its size
  in all. On ABCL, text also [takes long to decode](values.md#text), 35 seconds for
  1 MB on one machine, and so does JSON: 300 KB of empty arrays took 14 seconds.
- **Limit how long you wait and how many messages you take.** A stream can deliver an
  octet an hour, or small messages for ever. `max-size` is for one message.
- **Catch `protocol-beta-error`.** It covers every error that the library defines.
  Don't show its text to the stranger; it names your fields.
- **Maps can be made slow.** A map becomes a hash table of your Lisp, and someone who
  knows how it hashes strings can choose keys that collide. If that matters, keep
  `max-size` small enough that comparing each key with every other is bearable.
- **Check what the fields say.** A valid message can hold any number, any text and
  any number of values. An `int32` that you use as an index is still a stranger's.
- **Fields you don't know are kept,** and written again when the message is encoded.
  If that is wrong for you, decode with `:unknown-fields :discard` or `:error`.
- **Compare meanings, not octets.** Two different vectors of octets can be the same
  message. Where octets are signed, check the signature over the octets that came,
  never over a message encoded again.

## Schemas from strangers

`load-schema` has limits of its own, listed under [Limits](schemas.md#limits), and
a schema can't run code. It does define things: classes, accessors, and symbols
that are never collected, in Lisp packages with the schema's names. Load a
stranger's schema only in a program that has little to lose by that. The options
`packages` and `max-size` don't change it.
