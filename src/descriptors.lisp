;;;; src/descriptors.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; What a .proto file declares, as plain structures that mirror Google's
;;; descriptor.proto.  Names stay strings: no symbol is made from a schema
;;; until classes are.  The parser fills in what the file says; the linker adds
;;; what the names refer to, the features and the interpreted options.

(defstruct (descriptor (:copier nil))
  "What every declaration has."
  (name "" :type string)
  (full-name "" :type string)
  (file nil)
  (parent nil)
  (token nil)
  (comment nil :type (or null string))
  (options '() :type list)
  (option-values '() :type list)
  (features nil))

(defmethod print-object ((descriptor descriptor) stream)
  "Show the full name of DESCRIPTOR, and not what it is linked to."
  (print-unreadable-object (descriptor stream :type t)
    (write-string (if (string= (descriptor-full-name descriptor) "")
                      (descriptor-name descriptor)
                      (descriptor-full-name descriptor))
                  stream)))

(defstruct (file-descriptor (:include descriptor) (:copier nil))
  "A .proto file.  Its edition is 998 for proto2, 999 for proto3, and from 1000
on what descriptor.proto numbers it."
  (package "" :type string)
  (edition 998 :type integer)
  (imports '() :type list)
  (messages '() :type list)
  (enums '() :type list)
  (extensions '() :type list)
  (services '() :type list)
  (visible-files '() :type list)
  (option-files '() :type list))

(defstruct (import-declaration (:conc-name import-) (:copier nil) (:predicate nil))
  "An import of the file called NAME.  Its KIND is NIL, :PUBLIC, :WEAK or :OPTION."
  (name "" :type string)
  (kind nil :type symbol)
  (token nil)
  (file nil))

(defstruct (message-descriptor (:include descriptor) (:copier nil))
  "A message type."
  (fields '() :type list)
  (oneofs '() :type list)
  (messages '() :type list)
  (enums '() :type list)
  (extensions '() :type list)
  (extension-ranges '() :type list)
  (reserved-ranges '() :type list)
  (reserved-names '() :type list)
  (visibility nil :type symbol)
  (map-entry-p nil))

(defstruct (field-descriptor (:include descriptor) (:copier nil))
  "A field or an extension.  Its TYPE is a scalar type such as :INT32, or
:MESSAGE, :GROUP or :ENUM, with the descriptor of that type in REFERENCE."
  (number 0 :type integer)
  (number-token nil)
  (label nil :type symbol)
  (type nil :type symbol)
  (type-name nil :type (or null string))
  (type-token nil)
  (reference nil)
  (extendee-name nil :type (or null string))
  (extendee-token nil)
  (extendee nil)
  (oneof nil)
  (optional-keyword-p nil)
  (default nil)
  (default-p nil)
  (json-name nil :type (or null string))
  (packed-p nil))

(defstruct (oneof-descriptor (:include descriptor) (:copier nil))
  "A oneof.")

(defstruct (enum-descriptor (:include descriptor) (:copier nil))
  "An enum type."
  (enum-values '() :type list)
  (reserved-ranges '() :type list)
  (reserved-names '() :type list)
  (visibility nil :type symbol))

(defstruct (enum-value-descriptor (:include descriptor) (:copier nil))
  "A value of an enum."
  (number 0 :type integer))

(defstruct (service-descriptor (:include descriptor) (:copier nil))
  "A service."
  (methods '() :type list))

(defstruct (method-descriptor (:include descriptor) (:copier nil))
  "A method of a service."
  (input-name "" :type string)
  (input-token nil)
  (input nil)
  (client-streaming-p nil)
  (output-name "" :type string)
  (output-token nil)
  (output nil)
  (server-streaming-p nil))

(defstruct (range-descriptor (:include descriptor) (:copier nil))
  "A range of numbers, both ends included, for extensions or reserved."
  (start 0 :type integer)
  (end 0 :type (or integer (eql :max))))

(defstruct (option (:copier nil) (:predicate nil))
  "An option as it is written.  NAME is a list whose elements are strings, and
lists of one string for names in parentheses."
  (name '() :type list :read-only t)
  (literal nil :read-only t)
  (token nil :read-only t))

(defstruct (literal (:copier nil) (:predicate nil))
  "The value of an option or a default.  The KIND says what the VALUE is:
:IDENTIFIER, a string; :INTEGER; :FLOAT, a real number or a FLOAT-SENTINEL;
:STRING, octets; :LIST, a list of literals; :MESSAGE, a list of ENTRY."
  (kind nil :type symbol :read-only t)
  (value nil :read-only t)
  (token nil :read-only t))

(defstruct (entry (:copier nil) (:predicate nil))
  "A field in an option's message value.  NAME is a string, or a list of one
string for a name in brackets."
  (name nil :read-only t)
  (value nil :read-only t)
  (token nil :read-only t))
