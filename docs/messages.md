# Messages

A message is an instance of an ordinary CLOS class whose metaclass is
[`message-class`](#message-class). The slots with a field number are its
fields.

```lisp
(defclass public-key (message)
  ((algorithm :accessor algorithm :initarg :algorithm
              :number 1 :field-type :int32)
   (key :accessor key :initarg :key
        :number 2 :field-type :bytes))
  (:metaclass message-class))

(algorithm (make-instance 'public-key :algorithm 1))
=> 1
```

A field that isn't set is an unbound slot. Reading it gives its default and
leaves it unset:

```lisp
(let ((key (make-instance 'public-key)))
  (list (algorithm key) (slot-boundp key 'algorithm)))
=> (0 nil)
```

Encoding and decoding come with the milestones that follow.

## `message`

**Kind:** class.

The superclass of every message.

## `message-class`

**Kind:** metaclass, a subclass of `standard-class`.

The metaclass of message classes. A slot is a field if it has any of these
options:

| Option | Meaning |
|---|---|
| `:number` | the field number |
| `:field-type` | a scalar type such as `:int32`, or the name of a message class |
| `:label` | `:optional`, the default, `:required` or `:repeated` |
| `:default` | what the field reads as when it isn't set |
| `:oneof` | the name of the `oneof` the field belongs to |

Setting one member of a `oneof` through its accessor clears the others:

```lisp
(defclass choice (message)
  ((id :accessor id :number 1 :field-type :int32 :oneof key)
   (name :accessor name :number 2 :field-type :string :oneof key))
  (:metaclass message-class))

(let ((choice (make-instance 'choice)))
  (setf (id choice) 7
        (name choice) "seven")
  (list (id choice) (name choice)))
=> (0 "seven")
```

`(setf slot-value)` goes round the accessor, and clears nothing.
