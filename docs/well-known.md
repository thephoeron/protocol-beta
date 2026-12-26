# Well-known types

Google's well-known types are messages with a meaning that every library knows: a
time, a duration, a JSON value and so on. Their classes come with the library, in
the package `google.protobuf`. A schema that imports `google/protobuf/timestamp.proto`
or another of them uses these classes, with nothing to download or find.

They come from `any.proto`, `api.proto`, `duration.proto`, `empty.proto`,
`field_mask.proto`, `source_context.proto`, `struct.proto`, `timestamp.proto`,
`type.proto` and `wrappers.proto`. The names follow the
[usual rules](schemas.md#names), so `UInt32Value` is `google.protobuf:u-int32-value`.

They are ordinary [message classes](messages.md). The functions on this page
translate between them and what a Lisp program would use:

```lisp
(wrap-value 'google.protobuf:duration 3/2)
(google.protobuf:nanos (wrap-value 'google.protobuf:duration 3/2))
=> 500000000

(lisp-value (make-instance 'google.protobuf:duration :seconds 1 :nanos 500000000))
=> 3/2
```

If you gave `google.protobuf` a Lisp package of your own with the `packages` of
`load-schema`, that package gets classes of its own, and the functions take them
too.

## `lisp-value`

**Kind:** function.

**Syntax:** `lisp-value message` → `value`, `nanoseconds`

Returns what `message` means:

| Type | Value |
|---|---|
| `Timestamp` | a universal time, with the nanoseconds after it as a second value |
| `Duration` | an exact number of seconds: an integer or a ratio |
| `Struct` | a hash table (`equal`) from strings to values |
| `ListValue` | a vector of values |
| `Value` | `:null`, `t`, `nil`, a float, a string, a vector or a hash table |
| `FieldMask` | a list of its paths, strings as they are in the message |
| `BoolValue`, `Int32Value` and the other wrappers | what the field `value` holds |

Null, false and the empty list are `:null`, `nil` and `#()`, so they stay apart.

A universal time counts seconds from the start of 1900, and is negative before
that. `decode-universal-time` takes only the others.

Signals [`invalid-value`](conditions.md#invalid-value) if `message` holds something
outside the ranges that Google documents: a `Timestamp` before the year 1 or after
9999, a `Duration` of more than 10,000 years or whose nanoseconds have another
sign than its seconds, or a `Value` that holds nothing. A message of any other type
is a `type-error`.

```lisp
(multiple-value-bind (time nanoseconds)
    (lisp-value (make-instance 'google.protobuf:timestamp :seconds 951782400 :nanos 5))
  (list (multiple-value-list (decode-universal-time time 0)) nanoseconds))
=> ((0 0 0 29 2 2000 1 nil 0) 5)
```

## `wrap-value`

**Kind:** function.

**Syntax:** `wrap-value class value &optional nanoseconds` → `message`

The reverse: returns a message of `class`, one of the types above or its class,
that means `value`. `nanoseconds` belongs to a `Timestamp`, and is 0 unless given.
A `Duration` is made of any real number of seconds, rounded to nanoseconds, and a
number in a `Value` becomes a `double`.

Signals [`invalid-value`](conditions.md#invalid-value) if the type can't hold
`value`. A list is no value, because `nil` is false: use a vector.

```lisp
(let ((table (make-hash-table :test 'equal)))
  (setf (gethash "tags" table) #("a" :null nil))
  (encode-message (wrap-value 'google.protobuf:struct table)))
=> #(10 23 10 4 116 97 103 115 18 15 50 13 10 3 26 1 97 10 2 8 0 10 2 32 0)

(handler-case (wrap-value 'google.protobuf:int32-value (expt 2 31))
  (invalid-value (condition) (invalid-value-reason condition)))
=> "the field needs a signed integer of 32 bits"
```

## `Any`

An `Any` holds a message of any type: its encoding, and a URL that ends in the
full name of its type. The library looks at the name only, never at the network.

### `pack-any`

**Kind:** function.

**Syntax:** `pack-any message &key url-prefix` → `any`

Returns a `google.protobuf:any` that holds `message`. Its URL is `url-prefix`, a
slash and the name of the type; the prefix is `"type.googleapis.com"` unless
given. Signals [`invalid-value`](conditions.md#invalid-value) if the class of
`message` was defined without a [`:schema-name`](messages.md#message-class), and
what `encode-message` does.

### `unpack-any`

**Kind:** function.

**Syntax:** `unpack-any any &key start end max-size max-depth unknown-fields strict-utf-8 check-required` → `message`

Returns the message in `any`. The options are those of
[`decode-message`](messages.md#decode-message). Signals
[`unknown-type`](conditions.md#unknown-type) if there is no message class for its
type, and what `decode-message` does. Decoding a message with an `Any` in it
doesn't look inside, so one of an unknown type harms nothing until you unpack it.

```lisp
(let ((any (pack-any (wrap-value 'google.protobuf:string-value "tea"))))
  (list (google.protobuf:type-url any) (lisp-value (unpack-any any))))
=> ("type.googleapis.com/google.protobuf.StringValue" "tea")
```

### `any-type-name`

**Kind:** function.

**Syntax:** `any-type-name any` → `name`

Returns the full name of the type of the message in `any`, or `nil` if its URL has
no slash or nothing after the last one. A program that takes an `Any` from a stranger
should compare it with the types it expects before it unpacks the message.

```lisp
(any-type-name (make-instance 'google.protobuf:any :type-url "example.com/shop.Order"))
=> "shop.Order"
```

## `message-type-name`

**Kind:** function.

**Syntax:** `message-type-name class` → `name`

Returns the full name that its schema gives `class`, which is a message class, its
name or a message. `load-schema` notes it; a class you write yourself has the one in
its class option `:schema-name`, or `nil`.

```lisp
(message-type-name 'google.protobuf:any)
=> "google.protobuf.Any"
```

## `find-message-type`

**Kind:** function.

**Syntax:** `find-message-type name` → `class`

Returns the message class that a schema calls `name`, or `nil`. If two classes have
the name, it is the one defined last.

```lisp
(class-name (find-message-type "google.protobuf.Any"))
=> google.protobuf:any
```
