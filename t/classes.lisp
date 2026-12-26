;;;; t/classes.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta-test)

;;; Classes from schemas: names, options, documentation, and what is refused.
;;; Then messages of those classes: Biscuit's sample tokens, and random ones.

(defsuite classes :parent all
  :documentation "Classes and enums made from .proto files.")

(defun load-text (text &rest options)
  "Load the schema TEXT as test.proto, with OPTIONS for LOAD-SCHEMA.  Returns the
names of its types."
  (apply #'protocol-beta:load-schema "test.proto" :sources (list (list "test.proto" text)) options))

(defun load-problem (text &rest options)
  "The message of the SCHEMA-ERROR that LOAD-TEXT signals, or NIL."
  (handler-case (progn (apply #'load-text text options) nil)
    (protocol-beta:schema-error (condition) (princ-to-string condition))))

(defun find-name (name package)
  "The symbol called NAME, exported from PACKAGE."
  (multiple-value-bind (symbol status) (find-symbol name package)
    (assert (eq status :external))
    symbol))

(defun full-name (symbol)
  "The name of SYMBOL with that of its package, as a string."
  (format nil "~A:~A" (package-name (symbol-package symbol)) (symbol-name symbol)))

(defun slot-options (class name)
  "The field options of the slot called NAME of CLASS that were given, in order."
  (let ((slot (find name (c2mop:class-direct-slots (find-class class))
                    :key (lambda (slot) (symbol-name (c2mop:slot-definition-name slot)))
                    :test #'string=)))
    (loop for (option . fact) in protocol-beta::*field-options*
          when (slot-boundp slot fact)
            append (list option (slot-value slot fact)))))

(deftest names-become-lisp-names
    (:suite classes :claim "Names in camelCase, CamelCase, snake_case and capitals become hyphenated ones")
  (loop for (name lisp-name) in '(("PublicKey" "PUBLIC-KEY") ("public_key" "PUBLIC-KEY")
                                  ("publicKey" "PUBLIC-KEY") ("PUBLIC_KEY" "PUBLIC-KEY")
                                  ("HTTPServer" "HTTP-SERVER") ("SECP256R1" "SECP256R1")
                                  ("Ed25519" "ED25519") ("Utf8String" "UTF8-STRING")
                                  ("Outer.InnerOne" "OUTER.INNER-ONE") ("a" "A") ("A" "A") ("aB" "A-B")
                                  ("_a__b_" "-A--B-") ("optional_int32" "OPTIONAL-INT32")
                                  ("TestAllTypesProto3" "TEST-ALL-TYPES-PROTO3")
                                  ("FIELD_NAME__" "FIELD-NAME--") ("fooBAR" "FOO-BAR"))
        do (expect-equal lisp-name (protocol-beta::lisp-name name) :description name)))

(deftest schemas-become-classes
    (:suite classes :claim "Each message becomes a class and each enum an enum, in the Lisp package for the schema's")
  (let ((names (load-text "package pb_test.one; message OuterOne { message Inner { } enum Kind { NO_KIND = 0; } optional Inner in = 1; optional Kind kind = 2; oneof some_choice { bool yes = 3; } } enum Top { X = 0; }")))
    (expect-equal '("PB-TEST.ONE:TOP" "PB-TEST.ONE:OUTER-ONE" "PB-TEST.ONE:OUTER-ONE.KIND"
                    "PB-TEST.ONE:OUTER-ONE.INNER")
                  (mapcar #'full-name names))
    (destructuring-bind (top outer kind inner) names
      (expect-equal '((:x 0)) (protocol-beta:enum-values top))
      (expect-equal '((:no-kind 0)) (protocol-beta:enum-values kind))
      (let ((message (make-instance outer :in (make-instance inner) :kind :no-kind)))
        (expect-equal :no-kind (call (find-name "KIND" "PB-TEST.ONE") message))
        (call (list 'setf (find-name "YES" "PB-TEST.ONE")) nil message)
        (expect-equal (find-name "YES" "PB-TEST.ONE")
                      (protocol-beta:oneof-case message (find-name "SOME-CHOICE" "PB-TEST.ONE")))
        (expect-equal '(10 0 16 0 24 0) (encoded message))))
    (expect-equal '() (package-use-list "PB-TEST.ONE"))))

(deftest options-follow-the-schema
    (:suite classes :claim "A field's options say what its syntax and features mean, and nothing that is the default")
  (flet ((options (text &rest names)
           (let ((class (first (load-text text))))
             (mapcar (lambda (name) (slot-options class name)) names))))
    (expect-equal '((:number 1 :field-type :int32 :label :required)
                    (:number 2 :field-type :string :default "a" :verify-utf-8 nil)
                    (:number 3 :field-type :int32 :label :repeated :packed nil)
                    (:number 4 :field-type :int32 :label :repeated)
                    (:number 5 :field-type :bytes :label :repeated)
                    (:number 6 :field-type (:map :string :bool) :verify-utf-8 nil))
                  (options "package pb_test.two; message M { required int32 a = 1; optional string b = 2 [default = 'a']; repeated int32 c = 3; repeated int32 d = 4 [packed = true]; repeated bytes e = 5; map<string, bool> f = 6; }"
                           "A" "B" "C" "D" "E" "F"))
    (expect-equal '((:number 1 :field-type :int32 :presence :implicit)
                    (:number 2 :field-type :string)
                    (:number 3 :field-type :int32 :label :repeated)
                    (:number 5 :field-type (:map :int32 :string)))
                  (options "syntax = 'proto3'; package pb_test.two; message M { int32 a = 1; optional string b = 2; repeated int32 c = 3; map<int32, string> d = 5; }"
                           "A" "B" "C" "D"))
    (let ((name (find-name "M" "PB-TEST.TWO")))
      (expect-equal (list (list :number 1 :field-type name :delimited t)
                          (list :number 2 :field-type name)
                          (list :number 3 :field-type (list :map :int32 name)))
                    (options "edition = '2023'; package pb_test.two; message M { M a = 1 [features.message_encoding = DELIMITED]; M b = 2; map<int32, M> c = 3; }"
                             "A" "B" "C")))))

(deftest defaults-follow-the-schema
    (:suite classes :claim "An unset field reads as the default its schema gives")
  (let ((message (make-instance (second (load-text "package pb_test.defaults; message M { optional int64 a = 1 [default = -5]; optional E b = 2 [default = TWO_B]; optional bytes c = 3 [default = '\\x00\\xff']; optional float d = 4 [default = inf]; optional bool e = 5 [default = true]; optional E f = 6; } enum E { ONE = 1; TWO_B = 2; }")))))
    (flet ((value (name) (slot-value message (find-name name "PB-TEST.DEFAULTS"))))
      (expect-equal '(-5 :two-b t :one) (mapcar #'value '("A" "B" "E" "F")))
      (expect-equal '(0 255) (coerce (value "C") 'list))
      (expect-equal :infinity (protocol-beta:classify-float (value "D"))))))

(deftest comments-become-documentation
    (:suite classes :claim "Comments in a schema document the class, its slots and the enum")
  (destructuring-bind (enum class)
      (load-text (format nil "package pb_test.docs;~%// What M is.~%//   In two lines.~%message M {~%  optional int32 a = 1; // What a is.~%  optional int32 b = 2;~%  //~%  optional int32 c = 3;~%}~%/* What E is. */ enum E { X = 0; }~%"))
    (expect-equal (format nil "What M is.~%In two lines.") (documentation class 'type))
    (expect-equal "What E is." (documentation enum 'type))
    ;; CMUCL gives an empty string for a slot without documentation.
    (expect-equal '("What a is." "" "")
                  (mapcar (lambda (slot) (or (documentation slot t) ""))
                          (c2mop:class-direct-slots (find-class class))))))

(deftest closed-enums-stay-closed
    (:suite classes :claim "An enum of proto2 is closed and one of proto3 open")
  (expect (not (typep 5 (first (load-text "package pb_test.closed; enum E { A = 0; }")))))
  (expect (typep 5 (first (load-text "syntax = 'proto3'; package pb_test.open; enum E { A = 0; }")))))

(defun own-package (name &rest used)
  "The package NAME, which isn't one made for a schema, using the packages USED."
  (or (find-package name) (make-package name :use used)))

(deftest packages-are-chosen
    (:suite classes :claim "A schema without a package goes by its file's name, and the caller can choose another package")
  (expect-equal "TEST:M" (full-name (first (load-text "message M { }"))))
  (expect-equal "MY-PROTO:M"
                (full-name (first (protocol-beta:load-schema
                                   "a/my.proto" :sources '(("a/my.proto" "message M { }"))
                                                :packages '(("my" "MY-PROTO"))))))
  (expect-equal "PB-TEST.OTHER:M"
                (full-name (first (load-text "package a.b; message M { }"
                                             :packages '(("a.b" #:pb-test.other))))))
  (own-package '#:pb-test.taken)
  (expect-equal "test.proto:1:9: There is a Lisp package called PB-TEST.TAKEN already.  Choose the one for \"pb_test.taken\" with :PACKAGES."
                (load-problem "package pb_test.taken; message M { }"))
  (expect-equal nil (load-problem "package pb_test.taken; message M { }"
                                  :packages '(("pb_test.taken" #:pb-test.taken)))))

(deftest clashing-names-are-refused
    (:suite classes :claim "Two names that would be one in Lisp are refused before any class is made")
  (expect-equal "test.proto:1:98: \"foo_bar\" and \"fooBar\" would both be called PB-TEST.CLASH:FOO-BAR in Lisp."
                (load-problem "package pb_test.clash; message Before { } message M { optional int32 foo_bar = 1; optional int32 fooBar = 2; }"))
  (expect (null (find-class (find-symbol "BEFORE" "PB-TEST.CLASH") nil)))
  (expect-equal "test.proto:1:32: \"pb_test.clash.foo_bar\" and \"pb_test.clash.FooBar\" would both be called PB-TEST.CLASH:FOO-BAR in Lisp."
                (load-problem "package pb_test.clash; message FooBar { } enum foo_bar { X = 0; }"))
  (expect (search "\"A_B\" and \"aB\" would both be called :A-B"
                  (load-problem "syntax = 'proto2'; package pb_test.clash; enum E { A_B = 0; aB = 1; }")))
  (expect-equal nil (load-problem "package pb_test.same; enum E { option allow_alias = true; MOO = 0; moo = 0; }")))

(deftest common-lisp-is-left-alone
    (:suite classes :claim "A name never redefines a symbol of Common Lisp")
  (expect-equal nil (load-problem "package pb_test.cl; message List { optional int32 car = 1; }"))
  (own-package '#:pb-test.uses-cl '#:common-lisp)
  (expect-equal "test.proto:1:27: \"List\" would redefine the symbol LIST of Common Lisp."
                (load-problem "package other_cl; message List { }"
                              :packages '(("other_cl" #:pb-test.uses-cl)))))

(deftest inherited-symbols-are-used
    (:suite classes :claim "A symbol that a chosen package inherits names what has its name, and isn't exported")
  (let ((above (own-package '#:pb-test.above)))
    (export (intern "SHARED" above) above)
    (own-package '#:pb-test.below '#:pb-test.above)
    (expect-equal (list (intern "SHARED" above))
                  (load-text "package below; message Shared { }"
                             :packages '(("below" #:pb-test.below))))
    (expect-equal :inherited (nth-value 1 (find-symbol "SHARED" '#:pb-test.below)))))

(deftest sources-are-text-or-octets
    (:suite classes :claim "The contents of a source are a string or a vector of octets")
  (expect-equal 1 (length (protocol-beta:load-schema
                           "octets.proto" :sources (list (list "octets.proto" (utf-8 "message M { }"))))))
  (expect-signals type-error
      (protocol-beta:load-schema "octets.proto" :sources '(("octets.proto" #(message))))))

(deftest files-are-loaded-by-path
    (:suite classes :claim "A pathname is loaded from its directory, and a name is looked for in the current one")
  (let ((path (data-file "own/google/protobuf/any.proto")) (packages '(("any" #:pb-test.any))))
    (expect-equal '("PB-TEST.ANY:FIRST" "PB-TEST.ANY:SECOND")
                  (mapcar #'full-name (protocol-beta:load-schema path :packages packages)))
    (let ((*default-pathname-defaults* (data-file "own/google/protobuf/")))
      (expect-equal 2 (length (protocol-beta:load-schema "any.proto" :packages packages))))
    (expect-signals protocol-beta:schema-error
        (protocol-beta:load-schema path :packages packages :max-size 10))))

(deftest loading-again-keeps-messages
    (:suite classes :claim "Loading a changed schema again changes the classes in place")
  (let* ((class (first (load-text "package pb_test.again; message M { optional int32 a = 1; }")))
         (message (make-instance class :a 5)))
    (expect-equal (list class) (load-text "package pb_test.again; message M { optional int32 a = 2; optional int32 b = 3; }"))
    (expect-equal '(16 5) (encoded message))
    (expect-equal '(24 1) (encoded (make-instance class :b 1)))))

(deftest imports-are-loaded
    (:suite classes :claim "The types of imported files are made too, but not of those imported only for options")
  (protocol-beta:load-schema
   "main.proto" :sources '(("main.proto" "edition = '2024'; package pb_test.main; import 'part.proto'; import option 'hidden.proto'; message M { pb_test.part.P p = 1; }")
                           ("part.proto" "package pb_test.part; message P { }")
                           ("hidden.proto" "package pb_test.hidden; message H { }")))
  (expect (find-class (find-name "P" "PB-TEST.PART")))
  (expect-equal nil (find-package "PB-TEST.HIDDEN")))

;;; Definitions written by hand

(defun definition-problem (&rest options)
  "The reason for the INVALID-FIELD-DEFINITION that a class whose only slot has
OPTIONS signals, or NIL."
  (handler-case (progn (make-class 'refused-class (list* :name 'refused-slot options)) nil)
    (protocol-beta:invalid-field-definition (condition)
      (expect (search "REFUSED-SLOT" (princ-to-string condition)))
      (protocol-beta::invalid-field-definition-reason condition))))

(deftest wrong-options-are-refused
    (:suite classes :claim "A slot whose options don't describe a valid field is refused when its class is defined")
  (loop for (reason . options)
          in '(("needs a :NUMBER" :field-type :int32) ("not a field number" :number 0 :field-type :int32)
               ("not a field number" :number 536870912 :field-type :int32)
               ("own use" :number 19500 :field-type :int32) ("needs a :FIELD-TYPE" :number 1)
               ("not a field type" :number 1 :field-type :integer) ("not a field type" :number 1 :field-type nil)
               ("not a field type" :number 1 :field-type (:map :float :int32))
               ("not a field type" :number 1 :field-type (:map shade :int32))
               ("not a field type" :number 1 :field-type (:map :int32))
               ("not a field type" :number 1 :field-type (:map :int32 (:map :int32 :int32)))
               ("not a field type" :number 1 :field-type (:map :int32 :integer))
               ("not a label" :number 1 :field-type :int32 :label :many)
               ("not a kind of presence" :number 1 :field-type :int32 :presence :sometimes)
               ("not the name of a oneof" :number 1 :field-type :int32 :oneof "choice")
               ("can't have a default" :number 1 :field-type :int32 :label :repeated :default 1)
               ("can't have a default" :number 1 :field-type (:map :int32 :int32) :default 1)
               ("can't be the default" :number 1 :field-type :int32 :default "1")
               ("can't be the default" :number 1 :field-type :uint32 :default -1)
               ("can't be the default" :number 1 :field-type :float :default 1d300)
               ("can't be the default" :number 1 :field-type :bytes :default (256))
               ("can't be the default" :number 1 :field-type :bool :default :false)
               ("member of a oneof" :number 1 :field-type :int32 :label :required :oneof choice)
               ("member of a oneof" :number 1 :field-type (:map :int32 :int32) :oneof choice)
               ("no label" :number 1 :field-type (:map :int32 :int32) :label :repeated)
               ("initform" :number 1 :field-type :int32 :initform 5 :initfunction identity)
               ("shared" :number 1 :field-type :int32 :allocation :class))
        do (expect-equal t (and (search reason (or (apply #'definition-problem options) "accepted")) t)
                         :description (format nil "~A: ~S" reason options)))
  (expect (null (find-class 'refused-class nil))))

(deftest defaults-are-values
    (:suite classes :claim "A default is what the same value would be when decoded, whatever it was given as")
  (let ((message (make-instance (make-class 'with-defaults
                                            (slot-specification 'default-a 1 :float :default 1/2)
                                            (slot-specification 'default-b 2 :double :default 3)
                                            (slot-specification 'default-c 3 :bytes :default #(1 2))
                                            (slot-specification 'default-d 4 :double :default :-infinity)))))
    (expect-equal '(0.5f0 3d0) (list (slot-value message 'default-a) (slot-value message 'default-b)))
    (expect (typep (slot-value message 'default-c) 'protocol-beta::octets))
    (expect (equalp #(1 2) (slot-value message 'default-c)))
    (expect-equal :-infinity (protocol-beta:classify-float (slot-value message 'default-d)))))

(deftest shared-numbers-are-refused
    (:suite classes :claim "Two fields with one number are refused, and so is a class that inherits such a pair")
  (expect-signals protocol-beta:invalid-field-definition
      (make-class 'refused-class (slot-specification 'refused-a 1 :int32) (slot-specification 'refused-b 1 :int32)))
  (make-class 'number-above (slot-specification 'number-a 1 :int32))
  (c2mop:ensure-class 'number-below :direct-superclasses (list (find-class 'number-above))
                                    :metaclass (find-class 'protocol-beta:message-class)
                                    :direct-slots (list (slot-specification 'number-b 1 :int32)))
  (expect-signals protocol-beta:invalid-field-definition (encoded (make-instance 'number-below))))

(deftest refused-redefinitions-change-nothing
    (:suite classes :claim "A message class that is redefined wrongly stays as it was")
  (make-class 'kept (slot-specification 'kept-a 1 :int32))
  (expect-signals protocol-beta:invalid-field-definition
      (make-class 'kept (slot-specification 'kept-a 0 :int32)))
  (expect-equal '(8 5) (encoded (make-instance 'kept :kept-a 5))))

(deftest undefined-types-are-named
    (:suite classes :claim "A field whose type isn't defined is an error when it is used, and works once it is defined")
  ;; New each time, so that the test can be run again
  (setf (find-class 'early) nil
        (find-class 'late) nil)
  (make-class 'early (slot-specification 'early-a 1 'late))
  (expect-signals protocol-beta:invalid-field-definition (call 'early-a (make-instance 'early)))
  (make-class 'late (slot-specification 'late-a 1 :int32))
  (expect-equal nil (call 'early-a (make-instance 'early)))
  (expect-equal '(10 0) (encoded (make-instance 'early :early-a (make-instance 'late)))))

;;; Biscuit's sample tokens

(defun biscuit-samples ()
  "The names of the samples and their octets, in order of name."
  (sort (loop for path in (uiop:directory-files (data-file "biscuit/samples/") "*.bc")
              collect (list (pathname-name path) (file-octets path)))
        #'string< :key #'first))

(deftest biscuit-tokens-round-trip
    (:suite classes :claim "All 41 of Biscuit's sample tokens and their blocks come back octet for octet, but for the garbage in sample 4 and characters that this Lisp doesn't have")
  (protocol-beta:load-schema (data-file "biscuit/schema.proto"))
  (let ((refused '()) (blocks 0))
    (flet ((name (name) (find-name name "BISCUIT.FORMAT.SCHEMA"))
           (decode (class octets)
             (protocol-beta:decode-message class octets :unknown-fields :error :strict-utf-8 t)))
      (expect-equal 41 (length (biscuit-samples)))
      (loop for (sample octets) in (biscuit-samples)
            do (let ((token (decode (name "BISCUIT") octets)))
                 (expect (equalp octets (protocol-beta:encode-message token)))
                 (dolist (signed (cons (call (name "AUTHORITY") token)
                                       (coerce (call (name "BLOCKS") token) 'list)))
                   (let ((contents (call (name "BLOCK") signed)))
                     (incf blocks)
                     (handler-case (expect (equalp contents (protocol-beta:encode-message
                                                             (decode (name "BLOCK") contents))))
                       (protocol-beta:decode-error (condition)
                         (push (list sample (type-of condition)) refused))))))))
    (expect-equal 72 blocks)
    (expect-equal (if (> char-code-limit #x10000)
                      '("test004_random_block")
                      '("test004_random_block" "test021_parsing"))
                  (reverse (mapcar #'first refused)))
    (expect-equal (rest (assoc "test021_parsing" refused :test #'string=))
                  (unless (> char-code-limit #x10000) '(protocol-beta:unsupported-character)))))

;;; Google's schemas

(deftest google-schemas-become-classes
    (:suite classes :claim "Classes are made from each of Google's test schemas, and an empty message of each class encodes as nothing")
  (dolist (name (data-schemas))
    (when (supported-p (saved-tree name))
      (dolist (type (protocol-beta:load-schema name :directories (list (data-file "google/"))))
        (when (find-class type nil)
          (expect-equal '() (encoded (make-instance type) :check-required nil)))))))

;;; Random messages

(defun random-scalar (prng type)
  "A random value of the scalar TYPE, as decoding gives it."
  (flet ((choose (&rest values) (aref (coerce values 'vector) (prng-below prng (length values)))))
    (ecase type
      ((:int32 :sint32 :sfixed32) (draw (signed 32) prng))
      ((:int64 :sint64 :sfixed64) (draw (signed 64) prng))
      ((:uint32 :fixed32) (draw (unsigned 32) prng))
      ((:uint64 :fixed64) (draw (unsigned 64) prng))
      (:bool (choose t nil))
      (:float (protocol-beta::bits-single (draw (unsigned 32) prng)))
      (:double (protocol-beta::bits-double (draw (unsigned 64) prng)))
      (:string (map 'string #'code-char
                    (loop repeat (prng-below prng 12) collect (choose 0 32 65 127 128 233 #x7FF #x800 #xFFFD))))
      (:bytes (draw (octet-vectors 12) prng)))))

(defun random-value (prng field depth)
  "A random value of FIELD, with messages nested at most DEPTH deep."
  (ecase (protocol-beta::resolve-field field)
    (:scalar (random-scalar prng (protocol-beta::field-type field)))
    (:message (random-message prng (protocol-beta::field-referent field) (1- depth)))
    (:enum (let ((numbers (protocol-beta:enum-values (protocol-beta::field-type field))))
             (protocol-beta:enum-keyword (protocol-beta::field-type field)
                                         (second (nth (prng-below prng (length numbers)) numbers)))))))

(defun random-message (prng class depth)
  "A random message of CLASS, with some of its fields set through their accessors'
rules."
  (let ((message (make-instance class)))
    (loop for field across (protocol-beta::layout-fields (protocol-beta::class-layout class))
          for value-field = (or (protocol-beta::field-value-field field) field)
          do (when (and (zerop (prng-below prng 4))
                        (or (plusp depth) (not (eq (protocol-beta::resolve-field value-field) :message))))
               (setf (protocol-beta::field-value message field)
                     (ecase (protocol-beta::field-label field)
                       ((:optional :required) (random-value prng field depth))
                       (:repeated (coerce (loop repeat (prng-below prng 4)
                                                collect (random-value prng field depth))
                                          'vector))
                       (:map (apply #'table (loop repeat (prng-below prng 4)
                                                  collect (random-scalar prng (protocol-beta::field-key-type field))
                                                  collect (random-value prng value-field depth))))))
               (when (protocol-beta::field-oneof field)
                 (protocol-beta::clear-oneof-siblings message (protocol-beta::field-name field)))))
    message))

(defun all-types ()
  "The names of the classes with a field of every kind, in proto2, proto3 and an
edition, from Google's conformance tests."
  (loop for (file name package) in '(("google/protobuf/test_messages_proto2.proto" "TEST-ALL-TYPES-PROTO2"
                                      "PROTOBUF-TEST-MESSAGES.PROTO2")
                                     ("google/protobuf/test_messages_proto3.proto" "TEST-ALL-TYPES-PROTO3"
                                      "PROTOBUF-TEST-MESSAGES.PROTO3")
                                     ("conformance/test_protos/test_messages_edition2023.proto"
                                      "TEST-ALL-TYPES-EDITION2023"
                                      "PROTOBUF-TEST-MESSAGES.EDITIONS"))
        do (unless (find-package package)
             (protocol-beta:load-schema file :directories (list (data-file "google/"))))
        collect (find-name name package)))

(defun random-messages ()
  "A generator of random messages of the classes that ALL-TYPES gives."
  (let ((classes (coerce (mapcar #'find-class (all-types)) 'vector)))
    (make-generator (lambda (prng)
                      (random-message prng (aref classes (prng-below prng (length classes))) 3))
                    "messages with fields of every kind")))

(deftest random-messages-round-trip
    (:suite classes :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "A message decodes from its encoding as it was, and encodes the same again")
  (with-factors ((message (random-messages)))
    (let* ((octets (protocol-beta:encode-message message))
           (again (protocol-beta:decode-message (class-of message) octets)))
      (expect (same-message-p message again))
      (expect (equalp octets (protocol-beta:encode-message again))))))

(deftest changed-messages-only-signal-decode-error
    (:suite classes :trials 1000 :evidence (:max-failure-rate 1/200)
     :claim "Octets changed at random are decoded or refused with DECODE-ERROR, and what is decoded can be encoded")
  (with-factors ((message (random-messages)) (changes (list-of (unsigned 30) :min-length 1)))
    (let ((octets (protocol-beta:encode-message message)))
      (when (plusp (length octets))
        (loop for change in changes
              do (setf (aref octets (mod change (length octets))) (logand (ash change -16) 255)))
        (handler-case
            (let* ((decoded (protocol-beta:decode-message (class-of message) octets))
                   (again (protocol-beta:encode-message decoded)))
              (expect (same-message-p decoded (protocol-beta:decode-message (class-of message) again))))
          (protocol-beta:decode-error (condition)
            (expect (<= 0 (protocol-beta:decode-error-position condition) (length octets)))
            (expect (stringp (princ-to-string condition)))))))))

;;; Editions

(defparameter *mixed-features*
  "package pb_test.mixed~A;
option features.field_presence = IMPLICIT;
option features.repeated_field_encoding = EXPANDED;
option features.message_encoding = DELIMITED;
option features.enum_type = CLOSED;
option features.utf8_validation = NONE;
enum Closed { ONE = 1; TWO = 2; }
enum Open { option features.enum_type = OPEN; NONE = 0; SOME = 1; }
message Inner { int32 a = 1; }
message Outer {
  int32 implicit = 1;
  int32 explicit = 2 [features.field_presence = EXPLICIT];
  int32 required = 3 [features.field_presence = LEGACY_REQUIRED];
  repeated int32 expanded = 4;
  repeated int32 packed = 5 [features.repeated_field_encoding = PACKED];
  Inner group = 6;
  Inner prefixed = 7 [features.message_encoding = LENGTH_PREFIXED];
  repeated Closed closed = 8;
  repeated Open open = 9;
  string loose = 10;
  string strict = 11 [features.utf8_validation = VERIFY];
  map<int32, Inner> table = 12;
  oneof choice { int32 number = 13; Inner message = 14; }
}
"
  "The rest of a schema whose features change the encoding, some of them again for one
field.  ~A is the end of its package's name.")

(deftest features-change-the-encoding
    (:suite classes :claim "Every feature that bears on the encoding, set for a file and again for a field, encodes as protoc writes it")
  (dolist (edition '("2023" "2024"))
    (load-text (format nil "edition = '~A'; ~@?" edition *mixed-features* edition))
    (flet ((name (name) (find-name name (concatenate 'string "PB-TEST.MIXED" edition))))
      (let ((message (make-instance (name "OUTER") :implicit 0 :explicit 0 :required 0
                                                   :expanded '(1 2) :packed '(1 2)
                                                   :group (make-instance (name "INNER") :a 1)
                                                   :prefixed (make-instance (name "INNER") :a 0)
                                                   :closed '(:one :two) :open '(:some :none)
                                                   :loose (octets 255) :strict ""
                                                   :table (table 1 (make-instance (name "INNER") :a 2))
                                                   :number 0))
            ;; What protoc 37.1 makes of the same message
            (octets (hex "10 00 18 00 20 01 20 02 2a 02 01 02 33 08 01 34 3a 00 40 01 40 02 48 01 48 00 52 01 ff 62 06 08 01 12 02 08 02 68 00")))
        (expect (equalp octets (protocol-beta:encode-message message)) edition)
        (let ((decoded (protocol-beta:decode-message (name "OUTER") octets)))
          (expect (equalp octets (protocol-beta:encode-message decoded)))
          (expect-equal 0 (length (protocol-beta:unknown-fields decoded)))
          (expect-equal '(nil t t) (loop for field in '("IMPLICIT" "EXPLICIT" "REQUIRED")
                                         collect (and (protocol-beta:field-set-p decoded (name field))
                                                      t))))
        ;; The other form of each repeated field, a missing required field, a number
        ;; that the closed enum lacks and text that isn't UTF-8
        (expect-equal '(24 0 32 1 42 1 1) (encoded (decoded (name "OUTER") "18 00 22 01 01 28 01")))
        (expect-equal 'protocol-beta:missing-field (first (decoding-problem (name "OUTER") "08 01")))
        (let ((decoded (decoded (name "OUTER") "18 00 40 03 48 03")))
          (expect-equal '(64 3) (coerce (protocol-beta:unknown-fields decoded) 'list))
          (expect-equal '(3) (coerce (slot-value decoded (name "OPEN")) 'list)))
        (expect-equal 'protocol-beta:invalid-utf-8
                      (first (decoding-problem (name "OUTER") "18 00 5a 01 ff")))))))
