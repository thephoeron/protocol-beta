# Schemas

The library reads `.proto` files itself and makes classes from them. This page
says how, which files it accepts, how that compares with `protoc`, and what it
doesn't check.

## `load-schema`

**Kind:** function.

**Syntax:** `load-schema file &key directories sources packages max-size` → `names`

Defines a [message class](messages.md) for each message and an [enum](enums.md)
for each enum of a `.proto` file and of the files it imports. Returns a list of
the symbols that name those of the file itself.

`file` is a pathname, or a string: the name by which another `.proto` file would
import it. Files are looked for in three places, in this order:

1. `sources`, a list of lists of a name and the file's contents, a string or a
   vector of octets.
2. `directories`, a list of pathnames. By default it holds
   `*default-pathname-defaults*`. The directory of `file` comes first if that is
   a pathname.
3. The files that come with the library, those of `google/protobuf/`.

Google's [well-known types](well-known.md) have their classes already, and aren't
defined again unless `packages` gives `google.protobuf` another Lisp package.

```lisp
(load-schema "shop.proto"
             :sources '(("shop.proto" "
  syntax = 'proto3';
  package corner_shop;

  // What a customer asked for.
  message OrderLine {
    string item = 1;
    int32 howMany = 2;
    enum Wrapping { NONE = 0; GIFT_BOX = 1; }
    Wrapping wrapping = 3;
  }
")))

(encode-message (make-instance 'corner-shop:order-line :item "tea" :how-many 2 :wrapping :gift-box))
=> #(10 3 116 101 97 16 2 24 1)
```

Signals a [`schema-error`](conditions.md#schema-error), and defines no class, if a
file is missing or isn't valid, or if two names would be the same in Lisp.
Loading a schema again redefines its classes in place, and messages that exist
already follow as other instances do.

## Schemas in a system

A program that is built with [ASDF][] can have its schemas among its files. They
are read when it is built, and not again when it runs:

```common-lisp
(defsystem "shop"
  :defsystem-depends-on ("protocol-beta/asdf")
  :depends-on ("protocol-beta")
  :components ((:module "proto"
                :components (("protocol-beta/asdf:schema-file" "money")
                             ("protocol-beta/asdf:schema-file" "shop"
                              :depends-on ("money"))))
               (:file "shop" :depends-on ("proto"))))
```

[ASDF]: https://asdf.common-lisp.dev/

The component `"shop"` is the file `proto/shop.proto`. ASDF writes its
[Lisp source](#schema-source) as `shop-proto.lisp` among the compiled files, then
compiles and loads that. A change to a schema, or to one that it imports, makes
ASDF do so again.

A schema that imports another component's names it in `:depends-on`, so that
each class is defined once. Imports that no component before it defines are
defined with it. Two more options are for when the usual ones don't fit:

| Option | Default | Meaning |
|---|---|---|
| `:directories` | that of the component's module | the directories in which the schema and its imports are found by name, as strings relative to the system |
| `:packages` | none | the Lisp packages to use, as for `load-schema` |

A package named in `:packages` has to exist already if you use it for other
things, so define it in a file that the schema depends on.

### `schema-source`

**Kind:** function.

**Syntax:** `schema-source file &key directories sources packages max-size without` → `source`, `defined`, `read`

Returns the text of a Lisp file that defines what `load-schema` would define for the
same arguments: `defclass` forms, and calls of `ensure-enum`, `ensure-extension`
and `ensure-schema-package`. What the schemas named in `without`, a list of the
names they are imported by, define is left out, and has to be there before the
file is loaded. So is what Google's [well-known types](well-known.md) define, which
the library has. The other two values are lists of such names too: the schemas
whose definitions are in the source, and all that were read.

```lisp
(schema-source "note.proto"
               :sources '(("note.proto" "syntax = 'proto3'; message Note { string text = 1; }")))
=> ";;;; Made by PROTOCOL-BETA from the Protocol Buffers schema
;;;; note.proto
;;;; Change that instead of this file.

(in-package #:cl-user)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (protocol-beta:ensure-schema-package '#:note
    '(#:note
      #:text)))

(defclass note:note (protocol-beta:message)
  ((note:text :accessor note:text :initarg :text
    :number 1 :field-type :string :presence :implicit))
  (:metaclass protocol-beta:message-class)
  (:schema-name \"Note\"))
"
```

The source is for the Lisp that made it: how a float is written can differ.

### `ensure-schema-package`

**Kind:** function.

**Syntax:** `ensure-schema-package name symbols &key chosen` → `package`

Makes the Lisp package `name`, unless there is one, and exports from it the symbols
that have the names of `symbols`. The source of a schema calls it instead of
`defpackage` because several schemas can share a package. Signals a
[`schema-error`](conditions.md#schema-error) if a package `name` exists that wasn't
made for a schema, unless `chosen` is true.

## Names

| In the schema | In Lisp |
|---|---|
| the package `corner_shop.v1` | the package `CORNER-SHOP.V1`, which uses no other |
| the message `OrderLine` | the class `order-line` |
| the enum `Wrapping` inside it | the enum `order-line.wrapping` |
| the value `GIFT_BOX` | the keyword `:gift-box` |
| the field `howMany` or `how_many` | the slot, accessor and initarg `how-many` |
| a `oneof` | a symbol, for [`oneof-case`](messages.md#oneof-case) |
| the extension `gift_note` | a symbol, `gift-note`, for [`extension`](messages.md#extension) |
| a comment | the documentation of what it belongs to |

All these symbols are exported. A schema with no package goes by the name of its
file. Two names that would become one symbol where that matters, like the fields
`foo_bar` and `fooBar` of a message, are an error.

A Lisp package that exists already and wasn't made for a schema is never used by
accident: that is an error too. To choose the package, give `packages` a list of
lists of a schema's package and a Lisp package, such as
`(("corner_shop" #:shop))`. In one that you choose, a name that would redefine a
symbol of Common Lisp is refused.

## What it reads

- **proto2, proto3, and Editions 2023, 2024 and 2026.** `UNSTABLE`, which Google tries
  new features with, is refused.
- **The whole language:** messages, fields, enums, `oneof`, maps, groups,
  extensions, services, `reserved`, `export` and `local`, and options, custom
  ones included.
- **Features** resolved from file to message to field, with proto2 and proto3 as
  two early editions that have their own defaults.
- **Imports,** public, weak and option ones. The files that come with `protoc`,
  like `google/protobuf/descriptor.proto`, are part of the library and need no
  path.
- **CR LF and LF** line ends alike, with the same positions in errors.
- **Text in UTF-8.** ABCL and CMUCL refuse a string with a character above U+FFFF,
  since they [have none](values.md#text). A comment that has one, or that isn't
  UTF-8, is kept octet by octet.

The Lisp reader never sees a schema, and no symbol is made from one that isn't
valid.

## What newer editions ask for

Editions 2024 and 2026 have rules that don't change how a message is encoded. A file
that breaks one is refused, as by `protoc`, and each rule is a feature that the file can
turn off:

| Rule | From | Feature that turns it off |
|---|---|---|
| Names follow a style: `lower_snake_case` for packages, fields and oneofs, `TitleCase` for types, services and methods, `UPPER_SNAKE_CASE` for the values of enums. An underscore stands before a letter | 2024 | `enforce_naming_style = STYLE_LEGACY` |
| A field or oneof isn't called `descriptor`, nor `has_x`, `get_x`, `set_x`, `clear_x` or `x_value` beside one called `x` | 2026 | `enforce_naming_style = STYLE2024` |
| Another file uses only the messages and enums that are exported. In 2024 those are the ones outside any message, unless `export` or `local` stands before one. In 2026 they are the ones with `export` before them | 2024 | `default_symbol_visibility = EXPORT_ALL` |
| `export` stands only before a type outside any message, or an enum in a local message that reserves every number | 2026 | `default_symbol_visibility = EXPORT_TOP_LEVEL` |
| A message has at most 1500 fields and 1000 oneofs, a oneof 1200 fields, and an enum 1700 values | 2026 | `enforce_proto_limits = LEGACY_NO_EXPLICIT_LIMITS` |

`load-schema` exports every type from its Lisp package, whatever the schema says: which
types are local is between `.proto` files. In Edition 2026, a value of an enum can also
have [a name of its own in JSON](json.md#names-of-enum-values).

## How it compares with protoc

Two checks compare the library with `protoc` 37.1:

- Google's own test schemas compile to the same descriptors, field by field, as
  `protoc` makes of them. The tests hold `protoc`'s answers, so this runs on
  every Lisp.
- `t/tools/compare-with-protoc.lisp` takes valid schemas, changes a few tokens
  at random, and asks whether both accept or refuse the result. It needs a
  `protoc` program, so it is run by hand and is not part of the test suite.

`protoc` reports every error it finds; the library stops at the first one.

## What isn't checked

The library accepts some files that `protoc` refuses. Each of these is wrong in
a way that doesn't change how messages are encoded:

- Rules for generated code in other languages: `jstype`, `lite` files importing
  others, and the options that belong to C++ and Java.
- The `declaration` and `verification` options of extension ranges.
- Required fields left out of a message used as the value of an option.

## Limits

A schema can come from someone else too, so reading one is bounded:

- **Size:** 16 MiB for a file.
- **Nesting:** 31 levels of messages, as in `protoc`, and 100 of imports and of
  the values of options.
- **Names:** 1000 characters for a full name, and 100 parts for the name of a
  package.
- **Numbers:** 1000 digits.

`max-size` sets the first. Within these limits, a file can still take far more
memory than its size: one written for the purpose took 270 times as much on SBCL.
Some checks compare each declaration with many others, so the time can grow with
the square of the size. A schema also makes symbols, which stay. Load only schemas
from people you trust, or set a much smaller `max-size`.
