# Messages

A message is an instance of an ordinary CLOS class whose metaclass is
[`message-class`](#message-class). The slots with a field number are its
fields. Such classes come from a `.proto` file through
[`load-schema`](schemas.md#load-schema), or from a `defclass` form like this
one:

```lisp
(defclass public-key (message)
  ((algorithm :accessor algorithm :initarg :algorithm
              :number 1 :field-type :int32)
   (key :accessor key :initarg :key
        :number 2 :field-type :bytes))
  (:metaclass message-class))

(encode-message (make-instance 'public-key :algorithm 150))
=> #(8 150 1)

(algorithm (decode-message 'public-key #(8 150 1)))
=> 150
```

A field that isn't set is an unbound slot. Reading it gives its default and
leaves it unset:

```lisp
(let ((key (make-instance 'public-key)))
  (list (algorithm key) (field-set-p key 'algorithm)))
=> (0 nil)
```

## Values in Lisp

| Field | Value |
|---|---|
| `int32`, `uint64` and the other integers | an integer in the type's range |
| `bool` | `t` or `nil`, and nothing else |
| `float`, `double` | a float, or [a keyword or rational](values.md) for one that this Lisp doesn't have; any real number can be written |
| `string` | a string; see [Text that isn't UTF-8](#text-that-isnt-utf-8) |
| `bytes` | a vector of octets |
| an enum | a keyword, or an integer for a number the enum doesn't name; see [Enums](enums.md) |
| a message | an instance of its class, or `nil` if it isn't set |
| `repeated` | a vector; any sequence can be written |
| `map` | a hash table with the test `equal` |

An unset `repeated` field reads as an empty vector that can grow, and an unset
map as an empty hash table. Both are stored in the message, so they can be
filled in place. That is the one case where reading a field changes a message:
threads that share one shouldn't rely on it.

```lisp
(defclass tag-list (message)
  ((tags :accessor tags :number 1 :field-type :string :label :repeated)
   (counts :accessor counts :number 2 :field-type (:map :string :int32)))
  (:metaclass message-class))

(let ((list (make-instance 'tag-list)))
  (vector-push-extend "a" (tags list))
  (setf (gethash "b" (counts list)) 5)
  (encode-message list))
=> #(10 1 97 18 5 10 1 98 16 5)
```

## Classes

### `message`

**Kind:** class.

The superclass of every message.

### `message-class`

**Kind:** metaclass, a subclass of `standard-class`.

The metaclass of message classes. A slot is a field if it has any of these
options. Left out, they mean what Edition 2023 means by default.

| Option | Meaning |
|---|---|
| `:number` | the field number |
| `:field-type` | a scalar type such as `:int32`, the name of a message class or an enum, or `(:map key-type value-type)` |
| `:label` | `:optional`, the default, `:required` or `:repeated` |
| `:default` | what the field reads as when it isn't set |
| `:oneof` | the name of the `oneof` the field belongs to |
| `:presence` | `:explicit`, the default, or `:implicit` for a field that isn't written when it is zero, false or empty |
| `:packed` | whether repeated numbers are written packed; `t` by default. Both forms are always read |
| `:delimited` | whether a message is written as a group; `nil` by default |
| `:verify-utf-8` | whether a string has to be UTF-8; `t` by default |
| `:schema-name` | what the schema calls the field; by default the slot's name in lower case, with underscores for hyphens |
| `:json-name` | the field's name in JSON; by default the schema's in lowerCamelCase |

The class option `(:schema-name "shop.Order")` gives the full name that the schema
has for the class. An [`Any`](well-known.md#any) finds the class by it.

The class option `(:reserved-names "old_name" "older_name")` gives the names that the
schema reserves. [The text format](text-format.md#decode-text) steps over fields with
those names.

The class option `(:message-set t)` makes a class, and those below it, a
MessageSet: it has no fields, only [extensions](#extensions) that hold a message
each, written in the older form that proto2's `message_set_wire_format` asks for.

A field's slot can't have an `:initform` or be shared by its class. Wrong
options signal [`invalid-field-definition`](conditions.md#invalid-field-definition)
when the class is defined. A `:field-type` may name a class or enum that is
defined later.

Several threads can decode, encode and read messages at the same time, as long as no
two use one message that either changes. Define classes, enums and extensions before
the threads that use them start: that isn't guarded.

## Encoding and decoding

### `encode-message`

**Kind:** function.

**Syntax:** `encode-message message &key max-size max-depth check-required` → `octets`

Returns `message` as a fresh vector of octets. Fields come in order of their
numbers, the entries of a map in order of their keys, and unknown fields last,
so the same message gives the same octets on every Lisp. It isn't a canonical
form: other libraries, and other versions of this one, may write the same
message differently. Don't compare or sign octets that were encoded twice.

Signals an [`encode-error`](conditions.md#encode-error) if a field holds a value
that it can't, if a required field isn't set, unless `check-required` is
`nil`, or if the result is larger than `max-size` octets (no limit by default)
or nested deeper than `max-depth` messages (100 by default). A message that
contains itself meets the last limit.

### `decode-message`

**Kind:** function.

**Syntax:** `decode-message class octets &key start end max-size max-depth unknown-fields strict-utf-8 check-required` → `message`

Returns the message of `class`, a message class or its name, that `octets` from
`start` to `end` encode. Signals a [`decode-error`](conditions.md#decode-error)
if they aren't a valid encoding of one.

| Option | Default | Meaning |
|---|---|---|
| `max-size` | 64 MiB | the most octets to read, or `nil` for no limit |
| `max-depth` | 100 | how deeply messages may nest |
| `unknown-fields` | `:keep` | whether to `:keep` or `:discard` fields that the class doesn't have, or signal an `:error` |
| `strict-utf-8` | `nil` | whether text that isn't UTF-8 is an error even where the schema doesn't ask for that |
| `check-required` | `t` | whether a missing required field is an error |

The last value of a field counts, the values of a repeated field add up, and
those of a field that holds a message merge.

For octets from strangers, choose a `max-size` that fits what you expect. A
message takes more memory than its octets: one of two octets can stand for an
object.

```lisp
(handler-case (decode-message 'public-key #(18 5 1) :max-size 1000)
  (decode-error (condition)
    (princ-to-string condition)))
=> "The input ends inside a value at octet 2 in field key."
```

### `merge-message`

**Kind:** function.

**Syntax:** `merge-message target source` → `target`

Merges `source` into `target`, a message of the same class. Each field that is
set in `source` replaces the one in `target`, but the values of a repeated field
are added at the end, the entries of a map are added or replaced, and a field
that holds a message in both merges. This is what decoding the octets of both,
one after the other, would give. What `target` gets is a copy, so changing
`source` later doesn't change it. `source` must not contain itself.

```lisp
(let ((key (make-instance 'public-key :algorithm 1 :key #(1 2))))
  (merge-message key (make-instance 'public-key :algorithm 2))
  (list (algorithm key) (key key)))
=> (2 #(1 2))
```

## Fields

### `field-set-p`

**Kind:** function.

**Syntax:** `field-set-p message name` → `generalized-boolean`

True if the field in the slot `name` is set, which is to say that it would be
written. A repeated field or a map is set if it isn't empty, a field that holds
a message if that isn't `nil`, and one with implicit presence if its value
isn't zero, false or empty.

### `clear-field`

**Kind:** function.

**Syntax:** `clear-field message name` → `message`

Unsets the field in the slot `name`.

### `oneof-case`

**Kind:** function.

**Syntax:** `oneof-case message oneof` → `name`

The name of the slot that is set among the members of `oneof`, or `nil`. Setting
one member through its accessor clears the others:

```lisp
(defclass choice (message)
  ((id :accessor id :number 1 :field-type :int32 :oneof key)
   (name :accessor name :number 2 :field-type :string :oneof key))
  (:metaclass message-class))

(let ((choice (make-instance 'choice)))
  (setf (id choice) 7
        (name choice) "seven")
  (list (id choice) (name choice) (string (oneof-case choice 'key))))
=> (0 "seven" "NAME")
```

An `:after` method on the accessor does that, so don't define one of your own
for the same class. `(setf slot-value)` goes round it and clears nothing, and
so do two initargs. Encoding a message with two members set is an
`encode-error`.

### `unknown-fields`

**Kind:** function, with a `setf` function.

**Syntax:** `unknown-fields message` → `octets`

The fields that were read into `message` but that its class doesn't have, as the
octets they came in, and in their order. `encode-message` writes them back after
the others. Besides fields with an unknown number, these are ones whose octets
have another form than their type's, and numbers that a closed enum doesn't
have.

```lisp
(let ((key (decode-message 'public-key #(24 9 8 1))))
  (list (unknown-fields key) (encode-message key)))
=> (#(24 9) #(8 1 24 9))
```

Setting it to `nil` removes them. Setting it to octets that aren't fields signals
a `decode-error`.

## Extensions

An extension is a field that is defined apart from the message it belongs to. It
has a name, a symbol, but no slot and no accessor. A field and an extension of
one message may have the same name.

### `ensure-extension`

**Kind:** function.

**Syntax:** `ensure-extension name class &key number field-type label default packed delimited verify-utf-8 schema-name json-name` → `name`

Defines or redefines the extension `name` of `class`, a message class or its
name. `load-schema` does this for each `extend` in a schema. The options are those
of a [slot](#message-class), but the `schema-name` of an extension is a full one, like
`"shop.gift_note"`. Signals
[`invalid-field-definition`](conditions.md#invalid-field-definition) if they are
wrong, or if a field or another extension of the class has the number.

```lisp
(ensure-extension 'comment 'public-key :number 100 :field-type :string)
=> comment
```

Until an extension is defined, its value is kept among the
[unknown fields](#unknown-fields), and defining it doesn't change messages that
were decoded before.

### `extension`

**Kind:** function, with a `setf` function.

**Syntax:** `extension message name` → `value`

The value of the extension `name` of `message`, or its default if it isn't set.
It reads as a field does: a repeated one or a map is stored when it is first
read. Signals a `type-error` if the message's class has no such extension.

```lisp
(let ((key (make-instance 'public-key :algorithm 1)))
  (setf (extension key 'comment) "old")
  (extension (decode-message 'public-key (encode-message key)) 'comment))
=> "old"
```

### `extension-set-p`

**Kind:** function.

**Syntax:** `extension-set-p message name` → `generalized-boolean`

True if the extension `name` of `message` is set, as [`field-set-p`](#field-set-p)
says of a field.

### `clear-extension`

**Kind:** function.

**Syntax:** `clear-extension message name` → `message`

Unsets the extension `name` of `message`.

## Text that isn't UTF-8

A `string` field that verifies its text, as in proto3, refuses octets that aren't
UTF-8, both ways. proto2 doesn't verify, so there such text is read as a vector
of octets, which is written back unchanged. `strict-utf-8` makes it an error. The
same goes for UTF-8 with [characters that ABCL and CMUCL lack](values.md#text).
