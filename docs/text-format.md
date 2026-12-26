# The text format

Messages can be read from and written as text, in Google's [text format][]. It is good
for files that people write, such as settings and test data, and for looking at a
message. Between programs, use [`encode-message`](messages.md#encode-message).

[text format]: https://protobuf.dev/reference/protobuf/textformat-spec/

The examples on this page use this schema:

```lisp
(load-schema "herbs.proto" :sources '(("herbs.proto" "
  syntax = 'proto3';
  package herb_shop;
  import 'google/protobuf/any.proto';
  enum Part { PART_LEAF = 0; PART_ROOT = 1; }
  message Herb {
    string name = 1;
    Part part = 2;
    repeated int32 harvests = 3;
    Herb goes_with = 4;
    google.protobuf.Any extra = 5;
    reserved 'latin_name';
  }
")))
```

## `encode-text`

**Kind:** function.

**Syntax:** `encode-text message &key max-depth check-required single-line unknown-fields` → `string`

Returns `message` as text. Fields come in order of their numbers and the entries of a
map in order of their keys, each on a line of its own.

| Option | Default | Meaning |
|---|---|---|
| `max-depth` | 100 | how deeply messages may nest |
| `check-required` | `t` | whether a missing required field is an error |
| `single-line` | `nil` | whether to put everything on one line, with no line end after it |
| `unknown-fields` | `nil` | whether to write the fields that the class doesn't have, too |

Signals an [`encode-error`](conditions.md#encode-error) if a field holds a value that it
can't, as `encode-message` does.

```lisp
(encode-text (make-instance 'herb-shop:herb :name "ginger" :part :part-root :harvests '(9 10)
                                            :goes-with (make-instance 'herb-shop:herb :name "mint")))
=> "name: \"ginger\"
part: PART_ROOT
harvests: 9
harvests: 10
goes_with {
  name: \"mint\"
}
"

(encode-text (make-instance 'herb-shop:herb :name "ginger" :harvests '(9 10)) :single-line t)
=> "name: \"ginger\" harvests: 9 harvests: 10"
```

Unknown fields have no names or types in the message, so with `:unknown-fields t` they
are written by number, as well as their types can be guessed. That is for people to
read: `decode-text` can't read it back. Without the option they are left out.

```lisp
(encode-text (decode-message 'herb-shop:herb #(10 4 109 105 110 116 56 7 66 2 8 1))
             :single-line t :unknown-fields t)
=> "name: \"mint\" 7: 7 8 { 1: 1 }"
```

## `decode-text`

**Kind:** function.

**Syntax:** `decode-text class text &key max-size max-depth unknown-fields check-required` → `message`

Returns the message of `class`, a message class or its name, that `text` stands for.
`text` is a string, or a vector of octets in UTF-8. Signals a
[`decode-error`](conditions.md#decode-error) that says at which line and column the
trouble is, usually an [`invalid-text`](conditions.md#invalid-text).

| Option | Default | Meaning |
|---|---|---|
| `max-size` | 64 MiB | the most characters or octets to read, or `nil` for no limit |
| `max-depth` | 100 | how deeply messages may nest |
| `unknown-fields` | `:error` | whether a field that the class doesn't have, or a name that an enum doesn't have, is an `:error`, or left out with `:discard` |
| `check-required` | `t` | whether a missing required field is an error |

```lisp
(herb-shop:harvests
 (decode-text 'herb-shop:herb "
   # Dug up twice so far
   name: 'gin' 'ger'
   part: PART_ROOT
   harvests: [9, 0xA]
   goes_with < name: \"mint\" >"))
=> #(9 10)

(handler-case (decode-text 'herb-shop:herb "name: 'mint'
harvest: 5")
  (decode-error (condition) (princ-to-string condition)))
=> "There is no field \"harvest\" at line 2, column 1."
```

A name that the schema [reserves](messages.md#classes) is stepped over with its
value, whatever `unknown-fields` says, so that old files can still be read:

```lisp
(encode-text (decode-text 'herb-shop:herb "latin_name: 'Mentha' name: 'mint'") :single-line t)
=> "name: \"mint\""
```

## How values are written

| Type | Text |
|---|---|
| `int32` and every other integer | `250`; hexadecimal `0xFA` and octal `0372` are read too |
| `float`, `double` | a number, with the fewest digits that read back as the same value, or `nan`, `inf` or `-inf`; an `f` after it is read too |
| `bool` | `true` or `false`; `True`, `t`, `1` and so on are read too |
| `string`, `bytes` | text in quotes of either kind, with escape sequences such as `\n`, `\351` and `\u00e9`; several in a row are one |
| an enum | the name of the value in the schema, or a number that has no name |
| a message | its fields in braces; angle brackets are read too |
| a repeated field | the field once for each value; a list in square brackets is read too |
| a map | the field once for each entry, a message with a `key` and a `value` |
| a group | a message, under the name of its type |
| an extension | a field called `[package.name]` |

After a field's name comes a colon, which a message doesn't need. After its value can
come a comma or a semicolon. A comment goes from `#` to the end of its line.

A real number too large for its type is read as infinite, which the format's
specification asks for. An integer too large is an error, and so is a second value for a
field that isn't repeated.

A `string` that isn't UTF-8 is written with escape sequences, and read again as octets,
[where that is allowed](messages.md#text-that-isnt-utf-8).

## `Any`

An [`Any`](well-known.md#any) is written as the message in it, under its type URL:

```lisp
(encode-text (make-instance 'herb-shop:herb
                            :extra (pack-any (make-instance 'herb-shop:herb :name "mint")))
             :single-line t)
=> "extra { [type.googleapis.com/herb_shop.Herb] { name: \"mint\" } }"
```

If there is no class for its type, or the class doesn't have all of its fields, it is
written as the ordinary message that it is, with a `type_url` and a `value`, so that
nothing is lost. Both forms are read. The first is packed again as it is read, and its
octets can come in another order than they had.
