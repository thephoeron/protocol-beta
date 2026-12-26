# Streams

A file or a connection gives messages as a stream. These functions read a message from
one and write one to it, in the binary format, in [JSON](json.md) and in
[the text format](text-format.md).

```lisp
(defclass reading (message)
  ((sensor :accessor sensor :initarg :sensor :number 1 :field-type :string)
   (value :accessor value :initarg :value :number 2 :field-type :double))
  (:metaclass message-class))

(with-output-to-string (stream)
  (write-json (make-instance 'reading :sensor "roof" :value 21.5d0) stream))
=> "{\"sensor\":\"roof\",\"value\":21.5}"

(with-input-from-string (stream "sensor: 'cellar' value: 12")
  (sensor (read-text 'reading stream)))
=> "cellar"
```

A message is read into memory before it is decoded. Memory grows as the stream delivers,
so a length that claims two billion octets costs nothing until they come, and
`max-size` is the most that is read. A message is encoded before it is written, so one
that can't be encoded leaves nothing in the stream.

The binary functions take a stream of octets, opened with
`:element-type '(unsigned-byte 8)`, and the others a stream of characters. Give that the
external format UTF-8, which is what JSON and the text format are written in elsewhere.
None of them closes the stream. An error's position counts from the start of the message.

## One message

An encoded message doesn't say where it ends. Alone in a file, it ends with the file;
elsewhere something has to tell you its length.

### `read-message`

**Kind:** function.

**Syntax:** `read-message class stream &key length max-size max-depth unknown-fields strict-utf-8 check-required` → `message`

Returns the message of `class`, a message class or its name, that the next `length`
octets of `stream` encode, or without `length` all those up to its end. Signals
[`truncated-input`](conditions.md#truncated-input) if there are fewer than `length`, and
[`limit-exceeded`](conditions.md#limit-exceeded) if there are more than `max-size`, 64 MiB
by default. A `length` over `max-size` is refused before anything is read.

The other options, and the other errors, are those of
[`decode-message`](messages.md#decode-message).

### `write-message`

**Kind:** function.

**Syntax:** `write-message message stream &key max-size max-depth check-required` → `message`

Writes the octets of `message` to `stream`. The options and errors are those of
[`encode-message`](messages.md#encode-message).

## Many messages

A stream can hold any number of messages if each has its length in front, as a
variable-length integer. Google's libraries read and write the same octets: C++ and Java
call such messages delimited, and Python length-prefixed.

```lisp
(defun save-readings (readings path)
  (with-open-file (stream path :direction :output :if-exists :supersede
                               :element-type '(unsigned-byte 8))
    (dolist (reading readings)
      (write-delimited-message reading stream))))

(defun load-readings (path)
  (with-open-file (stream path :element-type '(unsigned-byte 8))
    (loop for reading = (read-delimited-message 'reading stream)
          while reading
          collect reading)))
```

### `read-delimited-message`

**Kind:** function.

**Syntax:** `read-delimited-message class stream &key max-size max-depth unknown-fields strict-utf-8 check-required` → `message` or `nil`

Returns the next message in `stream`, or `nil` if the stream ends where a message would
start. An end anywhere else signals [`truncated-input`](conditions.md#truncated-input).
The options are those of `read-message`, and `max-size` is for one message, not for the
stream.

After a message whose octets came but couldn't be decoded, the stream is at the next
message, so you can go on. After `truncated-input`, or a length that is over
`max-size` or isn't valid, you can't.

### `write-delimited-message`

**Kind:** function.

**Syntax:** `write-delimited-message message stream &key max-size max-depth check-required` → `message`

Writes the length of `message` and then its octets to `stream`. The options and errors
are those of [`encode-message`](messages.md#encode-message).

## JSON and the text format

Both are read up to the end of the stream. For a stream with a JSON value on each line,
read a line and give it to [`decode-json`](json.md#decode-json).

### `read-json`

**Kind:** function.

**Syntax:** `read-json class stream &key max-size max-depth unknown-fields check-required` → `message`

Returns the message of `class` that the characters of `stream` stand for in JSON.
`max-size` is the most characters to read, 64 Mi by default. The options and errors are
those of [`decode-json`](json.md#decode-json).

### `write-json`

**Kind:** function.

**Syntax:** `write-json message stream &key max-depth check-required defaults numeric-enums schema-names` → `message`

Writes `message` to `stream` as JSON. The options and errors are those of
[`encode-json`](json.md#encode-json).

### `read-text`

**Kind:** function.

**Syntax:** `read-text class stream &key max-size max-depth unknown-fields check-required` → `message`

Returns the message of `class` that the characters of `stream` stand for in the text
format. The options and errors are those of [`decode-text`](text-format.md#decode-text),
and `max-size` is as for `read-json`.

### `write-text`

**Kind:** function.

**Syntax:** `write-text message stream &key max-depth check-required single-line unknown-fields` → `message`

Writes `message` to `stream` in the text format. The options and errors are those of
[`encode-text`](text-format.md#encode-text).
