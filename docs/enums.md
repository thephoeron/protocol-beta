# Enums

A value of an enum is a keyword. An enum is known by a symbol, which is also the
name of a Lisp type. [`load-schema`](schemas.md#load-schema) defines those of a
`.proto` file, and `ensure-enum` defines one by hand:

```lisp
(ensure-enum 'algorithm '((:ed25519 0) (:secp256r1 1)))

(defclass signature (message)
  ((algorithm :accessor algorithm :initarg :algorithm
              :number 1 :field-type algorithm))
  (:metaclass message-class))

(encode-message (make-instance 'signature :algorithm :secp256r1))
=> #(8 1)
```

An enum is open or closed. A number that an open enum doesn't name is read as
that number, and can be written:

```lisp
(algorithm (decode-message 'signature #(8 7)))
=> 7
```

One that a closed enum doesn't name goes to the message's
[unknown fields](messages.md#unknown-fields), and the field stays unset. Enums
are closed in proto2 and open in proto3, and an edition's features say which.

## `ensure-enum`

**Kind:** function.

**Syntax:** `ensure-enum name numbered &key closed documentation schema-name names json-names` → `name`

Defines the enum called `name`, or defines it again. `numbered` is a list of its
values, each a list of a keyword and a number that fits in 32 bits. The first
value is the default of a field. Of two keywords with one number, that number
is read as the first. In a file that also uses `name` as a type, put the call in an
`eval-when` for every situation.

`schema-name` is the full name of the enum in its schema. `names` says what the
schema calls the values, for JSON and the text format, where that isn't the keyword
in upper case with underscores for hyphens: a list of lists of a string and a
keyword. `(("GiftBox" :gift-box))` is one. A keyword may have several names, and is
written as the first. `json-names` is a list like it of the names that JSON alone has for
the values, which may be any strings. `encode-json` writes those instead, and
`decode-json` reads either.

Signals [`invalid-field-definition`](conditions.md#invalid-field-definition) if
the values can't be those of an enum.

## `enum-values`

**Kind:** function.

**Syntax:** `enum-values name` → `list`

The values of the enum, as `ensure-enum` was given them.

```lisp
(enum-values 'algorithm)
=> ((:ed25519 0) (:secp256r1 1))
```

## `enum-number`

**Kind:** function.

**Syntax:** `enum-number name value` → `number`

The number of a keyword, or `nil` if the enum doesn't have it. An integer is
returned as it is.

```lisp
(list (enum-number 'algorithm :secp256r1) (enum-number 'algorithm 7) (enum-number 'algorithm :rsa))
=> (1 7 nil)
```

## `enum-keyword`

**Kind:** function.

**Syntax:** `enum-keyword name number` → `keyword`

The keyword for a number, or `nil` if the enum doesn't name it.

```lisp
(list (enum-keyword 'algorithm 0) (enum-keyword 'algorithm 7))
=> (:ed25519 nil)
```
