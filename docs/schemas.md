# Schemas

The library reads `.proto` files itself. This page says which files it accepts,
how that compares with `protoc`, and what it doesn't check. The functions that
make classes from a schema come with the next milestone; for now the schema
compiler is internal.

## What it reads

- **proto2, proto3, and Editions 2023 and 2024.** A file of Edition 2026 is
  refused by name until version 0.3.0.
- **The whole language:** messages, fields, enums, `oneof`, maps, groups,
  extensions, services, `reserved`, `export` and `local`, and options, custom
  ones included.
- **Features** resolved from file to message to field, with proto2 and proto3 as
  two early editions that have their own defaults.
- **Imports,** public, weak and option ones. The files that come with `protoc`,
  like `google/protobuf/descriptor.proto`, are part of the library and need no
  path.
- **CR LF and LF** line ends alike, with the same positions in errors.

No Lisp symbol is interned from a schema, and the Lisp reader never sees one.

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
- The naming style and visibility rules of Edition 2024. These come with
  version 0.3.0.

## Limits

A schema can come from someone else too, so reading one is bounded:

- **Size:** 16 MiB for a file.
- **Nesting:** 31 levels of messages, as in `protoc`, and 100 of imports and of
  the values of options.
- **Names:** 1000 characters for a full name, and 100 parts for the name of a
  package.
- **Numbers:** 1000 digits.

Within these, a file can still take far more memory than its size: one written
for the purpose took 270 times as much on SBCL. For schemas from people you don't
trust, set a smaller limit on size.
