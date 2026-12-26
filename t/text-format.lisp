;;;; t/text-format.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta-test)

(defsuite text-format :parent all
  :documentation "Google's text format.")

(defclass text-cut (protocol-beta:message)
  ((size :initarg :size :number 1 :field-type :float)
   (inner :initarg :inner :number 2 :field-type text-cut))
  (:metaclass protocol-beta:message-class)
  (:schema-name "pb_test.TextSample.Cut")
  (:documentation "The message of a group."))

(defclass text-sample (protocol-beta:message)
  ((small :initarg :small :number 1 :field-type :int32)
   (large :initarg :large :number 2 :field-type :uint64)
   (single :initarg :single :number 3 :field-type :float)
   (real-number :initarg :real-number :number 4 :field-type :double)
   (flag :initarg :flag :number 5 :field-type :bool)
   (text :initarg :text :number 6 :field-type :string)
   (loose :initarg :loose :number 7 :field-type :string :verify-utf-8 nil)
   (raw :initarg :raw :number 8 :field-type :bytes)
   (kind :initarg :kind :number 9 :field-type json-kind)
   (closed :initarg :closed :number 10 :field-type json-closed)
   (list :initarg :list :number 11 :field-type :sint64 :label :repeated)
   (closed-list :initarg :closed-list :number 12 :field-type json-closed :label :repeated)
   (texts :initarg :texts :number 13 :field-type :string :label :repeated)
   (below :initarg :below :number 14 :field-type text-sample)
   (each :initarg :each :number 15 :field-type text-sample :label :repeated)
   (by-name :initarg :by-name :number 16 :field-type (:map :string text-sample))
   (by-number :initarg :by-number :number 17 :field-type (:map :int32 json-closed))
   (cut :initarg :cut :number 18 :field-type text-cut :delimited t)
   (other-cut :initarg :other-cut :number 19 :field-type text-cut :delimited t :label :repeated)
   (either :initarg :either :number 20 :field-type :int32 :oneof choice)
   (or-else :initarg :or-else :number 21 :field-type text-sample :oneof choice)
   (anything :initarg :anything :number 22 :field-type google.protobuf:any))
  (:metaclass protocol-beta:message-class)
  (:schema-name "pb_test.TextSample")
  (:reserved-names "old" "older")
  (:documentation "A message with fields of every kind that the text format treats in its own way."))

(protocol-beta:ensure-extension 'text-note 'text-sample :number 100 :field-type :string
                                                        :schema-name "pb_test.note")
(protocol-beta:ensure-extension 'text-notes 'text-sample :number 101 :field-type 'text-sample
                                                         :label :repeated :schema-name "small")
(protocol-beta:ensure-extension 'text-lone 'text-sample :number 102 :field-type :int32 :schema-name "lone")

(defun text-of (text &rest options)
  "The message that TEXT stands for on a single line, or the text of the DECODE-ERROR."
  (handler-case (protocol-beta:encode-text
                 (apply #'protocol-beta:decode-text 'text-sample text options)
                 :check-required nil :single-line t)
    (protocol-beta:decode-error (condition) (princ-to-string condition))))

(defun expect-texts (cases)
  "Check each of CASES, a list of a text and what TEXT-OF gives for it."
  (loop for (text expected) in cases
        do (expect-equal expected (text-of text) :description text)))

;;; Reading

(deftest text-gaps
    (:suite text-format :claim "White space and comments can be anywhere between words, and a field can end in a comma or semicolon")
  (expect-texts
   `(("" "") ("  # nothing" "") ("small:1" "small: 1") ("small: 1;" "small: 1") ("small: 1," "small: 1")
     (,(format nil "# a~%small~C:~C# b~%#c~%~C1~C" (code-char 9) (code-char 13) (code-char 11) (code-char 12))
      "small: 1")
     ("small: 1 large: 2, flag: t; each {} each {}" "small: 1 large: 2 flag: true each {} each {}")
     ("text:'a'large:2" "large: 2 text: \"a\"")
     ("small: 1,," "Expected the name of a field but found \",\" at line 1, column 10.")
     ("small: 1;;" "Expected the name of a field but found \";\" at line 1, column 10.")
     (", small: 1" "Expected the name of a field but found \",\" at line 1, column 1.")
     ("small 1" "Expected \":\" but found \"1\" at line 1, column 7 in field small.")
     ("small:" "This isn't a number at line 1, column 7 in field small.")
     ("small" "Expected \":\" but found the end at line 1, column 6 in field small.")
     ("// a" "Expected the name of a field but found \"/\" at line 1, column 1.")
     ("}" "Expected the name of a field but found \"}\" at line 1, column 1.")))
  (expect-equal "There is no field \"b\" at line 3, column 2."
                (text-of (format nil "small: 1~%~% b: 2")))
  (expect-equal "small: 5" (text-of (utf-8 "small: 5")))
  (expect-equal "A string is not valid UTF-8 at octet 1." (text-of (octets 32 255)))
  (expect-signals type-error (protocol-beta:decode-text 'text-sample 5))
  (expect-signals type-error (protocol-beta:decode-text 'text-sample "" :unknown-fields :keep)))

(deftest text-integers
    (:suite text-format :claim "An integer is decimal, octal or hexadecimal, and refused if its field can't hold it")
  (loop for (text expected) in
        '(("0" "0") ("-0" "0") ("2147483647" "2147483647") ("-2147483648" "-2147483648")
          ("- # minus
             5" "-5")
          ("0x7fFFffff" "2147483647") ("0X1f" "31") ("-0x80000000" "-2147483648") ("010" "8") ("-017" "-15")
          ("00" "0")
          ("2147483648" "This number is out of range for the type int32")
          ("-0x80000001" "This number is out of range for the type int32")
          ("1.0" "The type int32 needs an integer") ("1f" "The type int32 needs an integer")
          ("1e3" "The type int32 needs an integer") (".5" "The type int32 needs an integer")
          ("08" "This isn't a number") ("0x" "This isn't a number") ("0xg" "This isn't a number")
          ("1a" "This isn't a number") ("0x1g" "This isn't a number") ("1.2.3" "This isn't a number")
          ("1e" "This isn't a number") ("1e+" "This isn't a number") ("." "This isn't a number")
          ("+1" "This isn't a number") ("true" "This isn't a number") ("'1'" "This isn't a number")
          ("--1" "This isn't a number"))
        for got = (text-of (concatenate 'string "small: " text))
        do (if (find (char expected 0) "-0123456789")
               (expect-equal (concatenate 'string "small: " expected) got :description text)
               (expect (eql 0 (search expected got)) (format nil "~A: ~A" text got))))
  (expect-texts
   '(("large: 18446744073709551615" "large: 18446744073709551615")
     ("large: 0x10000000000000000" "This number is out of range for the type uint64 at line 1, column 8 in field large.")
     ("large: -0" "The type uint64 has no negative numbers at line 1, column 8 in field large.")
     ("list: 0xFF list: -0x8000000000000000" "list: 255 list: -9223372036854775808")))
  (expect-equal "This number has too many digits at line 1, column 8 in field small."
                (text-of (concatenate 'string "small: " (make-string 1001 :initial-element #\1))))
  (expect-equal "This number is out of range for the type int32 at line 1, column 8 in field small."
                (text-of (concatenate 'string "small: 0x" (make-string 100000 :initial-element #\f)))))

(deftest text-reals
    (:suite text-format :claim "A real is decimal, with or without an f, and one that is too large is infinite")
  (loop for (text . bits) in
        '(("1.5" . #x3FC00000) ("1.5f" . #x3FC00000) ("15e-1" . #x3FC00000) ("1.5E0F" . #x3FC00000) ("3" . #x40400000)
          ("3f" . #x40400000) ("3." . #x40400000) (".5" . #x3F000000) ("0" . 0) ("-0" . #x80000000) ("-0.0f" . #x80000000)
          ("1e50" . #x7F800000) ("-1e50" . #xFF800000) ("1e-50" . 0) ("-1e-50" . #x80000000)
          ("1e99999999999999999999" . #x7F800000) ("-1e99999999999999999999" . #xFF800000)
          ("1e-99999999999999999999" . 0)
          ("inf" . #x7F800000) ("-Inf" . #xFF800000) ("INFINITY" . #x7F800000) ("- infinity" . #xFF800000)
          ("nan" . #x7FC00000) ("-NaN" . #x7FC00000))
        do (expect-equal bits (let ((octets (protocol-beta:encode-message
                                             (protocol-beta:decode-text 'text-sample (concatenate 'string "single: " text)))))
                                (reduce (lambda (high low) (+ (* 256 high) low)) (reverse (subseq octets 1))))
                         :description text))
  (dolist (text '("0x1" "-0x1" "012" "infinit" "e5" "'1'" "1ff" "f"))
    (expect (search " at line 1, column " (text-of (concatenate 'string "single: " text))) text))
  (expect-texts '(("real_number: 1e9999 single: 0.1" "single: 0.1 real_number: inf")
                  ("real_number: -1e309" "real_number: -inf")
                  ("real_number: -nan" "real_number: nan"))))

(deftest text-booleans-and-enums
    (:suite text-format :claim "Booleans and enums are read as words or numbers, and nothing near them")
  (loop for (text . value) in '(("true" . "true") ("True" . "true") ("t" . "true") ("1" . "true") ("0x01" . "true")
                                ("false" . "false") ("False" . "false") ("f" . "false") ("00" . "false"))
        do (expect-equal (concatenate 'string "flag: " value) (text-of (concatenate 'string "flag: " text))))
  (dolist (text '("TRUE" "T" "2" "-1" "1.0" "'true'" "yes"))
    (expect (search " in field flag." (text-of (concatenate 'string "flag: " text))) text))
  (expect-texts
   `(("kind: bigOne" "kind: bigOne") ("kind: BIG" "kind: bigOne") ("kind: -5" "kind: LESS") ("kind: 0x7" "kind: 7")
     ("kind: big" ,(format nil "The enum ~S has no such value at line 1, column 7 in field kind." 'json-kind))
     ("closed: 3" ,(format nil "The enum ~S has no such value at line 1, column 9 in field closed." 'json-closed))
     ("closed: 2" "closed: SECOND")
     ("kind: 'NONE'" "This isn't a number at line 1, column 7 in field kind."))))

(deftest text-strings
    (:suite text-format :claim "A string is in either kind of quotes, in parts, with every escape sequence and nothing looser")
  (loop for (text codes) in
        '(("'a' \"b\"'c' # d
            'e'" (97 98 99 101))
          ("'\"'" (34)) ("\"'\"" (39)) ("''" ())
          ("'\\a\\b\\t\\n\\v\\f\\r\\\\\\'\\\"\\?'" (7 8 9 10 11 12 13 92 39 34 63))
          ("'\\0\\1234\\x213\\xF\\X41'" (0 83 52 33 51 15 65))
          ("'\\303\\251\\xe2\\x82\\xACz'" (233 #x20AC 122))
          ("'\\303' '\\251'" (233)) ("'\\303\\251ab\\303\\251'" (233 97 98 233))
          ("'\\u00e9\\U000020AC\\u12345'" (233 #x20AC #x1234 53)))
        do (expect-equal (map 'string #'code-char codes)
                         (slot-value (protocol-beta:decode-text 'text-sample (concatenate 'string "text: " text)) 'text)
                         :description text))
  ;; U+1F600, as an escape sequence and as octets
  (if (<= char-code-limit #x10000)
      (dolist (text '("'\\U0001F600'" "'\\360\\237\\230\\200'"))
        (expect-signals protocol-beta:unsupported-character
            (protocol-beta:decode-text 'text-sample (concatenate 'string "text: " text))))
      (expect-equal '(#x1F600 #x1F600)
                    (map 'list #'char-code
                         (slot-value (protocol-beta:decode-text 'text-sample "text: '\\U0001F600' '\\360\\237\\230\\200'")
                                     'text))))
  (loop for (text problem) in
        `(("'a" "This string has no end on its line at line 1, column 7")
          ("'a\"" "This string has no end on its line at line 1, column 7")
          (,(format nil "'a~%'") "This string has no end on its line at line 1, column 7")
          ("'a\\" "Expected an escape sequence but found the end at line 1, column 10")
          (,(format nil "'a\\~%'") "Expected an escape sequence but found the character U+000A")
          ("'\\q'" "Expected an escape sequence but found \"q\" at line 1, column 9")
          ("'\\8'" "Expected an escape sequence but found \"8\"")
          ("'\\x'" "This escape sequence needs a hexadecimal digit at line 1, column 10")
          ("'\\u123'" "This escape sequence needs 4 hexadecimal digits at line 1, column 10")
          ("'\\U0010FFF'" "This escape sequence needs 8 hexadecimal digits")
          ("'\\U00110000'" "U+110000 isn't a character at line 1, column 10")
          ("'\\ud83d\\ude00'" "U+D83D isn't a character") ("'\\udfff'" "U+DFFF isn't a character")
          (,(format nil "'a~C'" (code-char 0)) "A string can't hold the character U+0000: write it as an escape sequence at line 1, column 9")
          ("'a\\300'" "A string is not valid UTF-8 at line 1, column 7")
          (,(format nil "'\\~C'" (code-char 1635)) "Expected an escape sequence but found the character U+0663")
          ,@(when (code-char #xD800)
              `((,(format nil "'~C'" (code-char #xD800)) "This string holds half of a surrogate pair")
                (,(format nil "'~C\\200'" (code-char #xD800)) "This string holds half of a surrogate pair")))
          ("5" "Expected a string but found \"5\"") ("a" "Expected a string but found \"a\""))
        for got = (text-of (concatenate 'string "text: " text))
        do (expect (eql 0 (search problem got)) (format nil "~A: ~A" text got)))
  ;; What isn't UTF-8 is kept where it may be.
  (flet ((octets-of (field text)
           (coerce (slot-value (protocol-beta:decode-text 'text-sample text) field) 'list)))
    (expect-equal '(97 255) (octets-of 'loose "loose: 'a\\xff'"))
    (expect-equal '(97 255) (octets-of 'raw "raw: 'a\\xff'"))
    (expect-equal '(195 169 10) (octets-of 'raw "raw: '\\u00e9\\n'"))
    (expect-equal '(#\a) (octets-of 'loose "loose: 'a'"))))

(deftest text-messages
    (:suite text-format :claim "A message is in braces or angle brackets that match, after a colon or not")
  (expect-texts
   '(("below { small: 1 }" "below { small: 1 }") ("below: < small: 1 >" "below { small: 1 }")
     ("below{below<>}" "below { below {} }")
     ("below { small: 1 >" "Expected the name of a field but found \">\" at line 1, column 18 in field below.")
     ("below < }" "Expected the name of a field but found \"}\" at line 1, column 9 in field below.")
     ("below { " "Expected \"}\" but found the end at line 1, column 9 in field below.")
     ("below 5" "Expected \"{\" but found \"5\" at line 1, column 7 in field below.")
     ("below [{}]" "Expected \"{\" but found \"[\" at line 1, column 7 in field below.")
     ("below { below { smal: 1 } }" "There is no field \"smal\" at line 1, column 17 in field below.below.")
     ;; One field, or one member of a oneof, once
     ("small: 1 small: 1" "The field small has a value already at line 1, column 15 in field small.")
     ("below {} below {}" "The field below has a value already at line 1, column 15 in field below.")
     ("either: 1 or_else {}"
      "The field or_else or another member of its oneof has a value already at line 1, column 18 in field or-else.")
     ;; Only the names of the schema
     ("real-number: 1" "There is no field \"real\" at line 1, column 1.")
     ("realNumber: 1" "There is no field \"realNumber\" at line 1, column 1.")
     ("Small: 1" "There is no field \"Small\" at line 1, column 1.")
     ("1: 1" "Expected the name of a field but found \"1\" at line 1, column 1."))))

(deftest text-lists
    (:suite text-format :claim "The values of a repeated field come one by one, in lists, or both, in order")
  (expect-texts
   '(("list: 1 list: [2, 3] list: [] small: 4 list: [ 5 ]" "small: 4 list: 1 list: 2 list: 3 list: 5")
     ("texts: ['a' 'b', 'c']" "texts: \"ab\" texts: \"c\"")
     ("each [{small: 1}, <>] each: [{}]" "each { small: 1 } each {} each {}")
     ("list: [1,]" "This isn't a number at line 1, column 10 in field list.")
     ("list: [,1]" "This isn't a number at line 1, column 8 in field list.")
     ("list: [1 2]" "Expected \",\" or \"]\" but found \"2\" at line 1, column 10 in field list.")
     ("list: [1; 2]" "Expected \",\" or \"]\" but found \";\" at line 1, column 9 in field list.")
     ("list: [1" "Expected \",\" or \"]\" but found the end at line 1, column 9 in field list.")
     ("list: [[1]]" "This isn't a number at line 1, column 8 in field list.")
     ("list [1]" "Expected \":\" but found \"[\" at line 1, column 6 in field list.")
     ("small: [1]" "This isn't a number at line 1, column 8 in field small."))))

(deftest text-maps
    (:suite text-format :claim "An entry of a map is a message with a key and a value, either of which can be missing")
  (expect-texts
   '(("by_name { key: 'b' value { small: 1 } } by_name [<value: {} key: 'a'>, {}]"
      "by_name { key: \"\" value {} } by_name { key: \"a\" value {} } by_name { key: \"b\" value { small: 1 } }")
     ("by_number { key: 1 value: SECOND } by_number { key: 1 }" "by_number { key: 1 value: FIRST }")
     ("by_number { value: SECOND }" "by_number { key: 0 value: SECOND }")
     ("by_number { key 1 }" "Expected \":\" but found \"1\" at line 1, column 17 in field by-number.")
     ("by_number { value SECOND }" "Expected \":\" but found \"S\" at line 1, column 19 in field by-number.")
     ("by_number { key: 1 key: 1 }" "This entry has a second one at line 1, column 20 in field by-number.")
     ("by_number { value: 1 value: 1 }" "This entry has a second one at line 1, column 22 in field by-number.")
     ("by_number { keys: 1 }" "An entry of a map has no field \"keys\" at line 1, column 13 in field by-number.")
     ("by_number: 5" "Expected \"{\" but found \"5\" at line 1, column 12 in field by-number.")
     ("by_name { key: '\\xff' }" "A string is not valid UTF-8 at line 1, column 16 in field by-name.")))
  (expect-equal "by_number { key: 2 value: FIRST }"
                (text-of "by_number { key: 1 value: 9 } by_number { key: 2 value: 1 other: 5 }" :unknown-fields :discard)))

(deftest text-groups
    (:suite text-format :claim "A group has the name of its type, and other fields written as groups their own")
  (expect-texts
   '(("Cut { size: 1 }" "Cut { size: 1 }") ("cut: <>" "Cut {}")
     ("other_cut {} other_cut { inner {} }" "other_cut {} other_cut { inner {} }")
     ("CUT {}" "There is no field \"CUT\" at line 1, column 1.")
     ("Other_cut {}" "There is no field \"Other_cut\" at line 1, column 1.")))
  ;; Two groups of the same type in classes without schema names
  (expect-equal "" (protocol-beta:encode-text (make-instance 'grouped)))
  (let ((message (make-instance 'grouped :one (make-instance 'sample))))
    (expect (search "one {}" (protocol-beta:encode-text message)))))

(deftest text-extensions
    (:suite text-format :claim "An extension has its full name in brackets, with white space and comments wherever")
  (expect-texts
   `(("[pb_test.note]: 'a'" "[pb_test.note]: \"a\"")
     (,(format nil "[ pb_test # which~% .no te ]: 'a'") "[pb_test.note]: \"a\"")
     ;; An extension and a field with one name
     ("[small] { small: 1 } small: 2" "small: 2 [small] { small: 1 }")
     ("[large]: 1" "There is no extension \"large\" here at line 1, column 1.")
     ("[lone]: 1" "[lone]: 1") ("lone: 1" "There is no field \"lone\" at line 1, column 1.")
     ("note: 'a'" "There is no field \"note\" at line 1, column 1.")
     ("pb_test.note: 'a'" "There is no field \"pb_test\" at line 1, column 1.")
     ("[]: 1" "\"\" is neither the name of an extension nor a type URL at line 1, column 1.")
     ("[pb_test..note]: 1" "\"pb_test..note\" is neither the name of an extension nor a type URL at line 1, column 1.")
     ("[pb-test.note]: 1" "\"pb-test.note\" is neither the name of an extension nor a type URL at line 1, column 1.")
     ("[pb_test.1]: 1" "\"pb_test.1\" is neither the name of an extension nor a type URL at line 1, column 1.")
     ("[pb_test.note: 1" "Expected \"]\" but found \":\" at line 1, column 14.")
     ("[pb_test.note" "Expected \"]\" but found the end at line 1, column 14.")
     ("[a/pb_test.TextSample] {}" "There is no extension \"a/pb_test.TextSample\" here at line 1, column 1.")))
  (expect-equal "[pb_test.note]: \"a\" [pb_test.note]: \"b\""
                (substitute #\Space #\Newline
                            (string-right-trim '(#\Newline)
                                               (format nil "~{~A~}" (mapcar (lambda (note)
                                                                              (let ((message (make-instance 'text-sample)))
                                                                                (setf (protocol-beta:extension message 'text-note) note)
                                                                                (protocol-beta:encode-text message)))
                                                                            '("a" "b")))))))

(deftest text-any
    (:suite text-format :claim "An Any is the message in it under its type URL, or its two fields")
  (let ((packed "anything { [type.googleapis.com/pb_test.TextSample] { small: 5 anything { [a.b/x-1/%2f/pb_test.TextSample.Cut] {} } } }"))
    (expect-equal packed (text-of packed))
    (let ((any (slot-value (protocol-beta:decode-text 'text-sample packed) 'anything)))
      (expect-equal "pb_test.TextSample" (protocol-beta:any-type-name any))
      (expect-equal 5 (slot-value (protocol-beta:unpack-any any) 'small))))
  (expect-texts
   '(("anything { [ a / pb_test.TextSample ]: < > ; }" "anything { [a/pb_test.TextSample] {} }")
     ("anything { type_url: 'a/pb_test.TextSample' value: '\\010\\5' }" "anything { [a/pb_test.TextSample] { small: 5 } }")
     ;; What the short form can't show is left as it is.
     ("anything { type_url: 'a/pb_test.TextSample' value: '\\010' }"
      "anything { type_url: \"a/pb_test.TextSample\" value: \"\\010\" }")
     ("anything { type_url: 'a/pb_test.TextSample' value: '\\xf8\\x06\\0' }"
      "anything { type_url: \"a/pb_test.TextSample\" value: \"\\370\\006\\000\" }")
     ("anything { type_url: 'a/pb_test.Nowhere' }" "anything { type_url: \"a/pb_test.Nowhere\" }")
     ("anything { type_url: 'a b/pb_test.TextSample' }" "anything { type_url: \"a b/pb_test.TextSample\" }")
     ("anything { type_url: '/pb_test.TextSample' }" "anything { type_url: \"/pb_test.TextSample\" }")
     ("anything { type_url: 'pb_test.TextSample' }" "anything { type_url: \"pb_test.TextSample\" }")
     ("anything {}" "anything {}")
     ("anything { [a/pb_test.Nowhere] {} }"
      "There is no message class for the type URL \"a/pb_test.Nowhere\" at line 1, column 12 in field anything.")
     ("anything { [pb_test.TextSample] {} }"
      "There is no extension \"pb_test.TextSample\" here at line 1, column 12 in field anything.")
     ("anything { [/pb_test.TextSample] {} }"
      "\"/pb_test.TextSample\" is neither the name of an extension nor a type URL at line 1, column 12 in field anything.")
     ("anything { [//pb_test.TextSample] {} }"
      "\"//pb_test.TextSample\" is neither the name of an extension nor a type URL at line 1, column 12 in field anything.")
     ("anything { [a/%2/pb_test.TextSample] {} }"
      "\"a/%2/pb_test.TextSample\" is neither the name of an extension nor a type URL at line 1, column 12 in field anything.")
     ("anything { [a/%g0/pb_test.TextSample] {} }"
      "\"a/%g0/pb_test.TextSample\" is neither the name of an extension nor a type URL at line 1, column 12 in field anything.")
     ("anything { [a/pb_test.TextSample] {} [a/pb_test.TextSample] {} }"
      "The field type_url has a value already at line 1, column 38 in field anything.")
     ("anything { value: '' [a/pb_test.TextSample] {} }"
      "The field value has a value already at line 1, column 22 in field anything.")
     ("anything { [a/pb_test.TextSample] 5 }"
      "Expected \"{\" but found \"5\" at line 1, column 35 in field anything.")))
  ;; A message in an Any has to have its required fields too.
  (let ((name "pb_test.Strict"))
    (unwind-protect
         (progn
           (setf (gethash name protocol-beta::*message-types*) (find-class 'strict))
           (let ((text "anything { [a/pb_test.Strict] { needed: 1 } }"))
             (expect-equal "The required field also is missing at line 1, column 44 in field anything." (text-of text))
             (expect-equal text (text-of text :check-required nil)))
           (let ((json "{\"@type\":\"a/pb_test.Strict\",\"needed\":1}"))
             (expect-equal "The required field also is missing."
                           (json-of 'google.protobuf:any json))
             (expect-equal json (protocol-beta:encode-json
                                 (protocol-beta:decode-json 'google.protobuf:any json :check-required nil)
                                 :check-required nil))))
      (remhash name protocol-beta::*message-types*))))

(deftest text-ignored-fields
    (:suite text-format :claim "Reserved names, and on request unknown ones, are stepped over, but have to be well-formed")
  (dolist (value '(": 1" ": -0x1" ": 1.5f" ": a" ": -inf" ": 'a' \"b\"" " {}" ": < a: 1, [b.c]: 2; [d/e] {} f { g: [] } >"
                   ": []" ": [1, 'a' 'b', -nan]" " [{}, <a: 1>]" ": [{}, 5]"))
    (expect-equal "small: 1" (text-of (format nil "old~A small: 1" value)) :description value)
    (expect-equal "small: 1" (text-of (format nil "other~A, small: 1" value) :unknown-fields :discard) :description value)
    (expect-equal "small: 1" (text-of (format nil "[oth.er]~A small: 1" value) :unknown-fields :discard) :description value)
    (expect-equal "There is no field \"other\" at line 1, column 1." (text-of (format nil "other~A" value))))
  (dolist (value '("" ":" " 5" ": -a" ": [1" ": [[1]]" ": [1,]" ": {" ": {a}" ": {a 5}" " [1]" ": 0x" ": 'a"
                   ": {]: 5}" ": }"))
    (expect (search " at line 1, column " (text-of (format nil "older~A" value))) value))
  (expect-equal "closed_list: SECOND"
                (text-of "closed: 9 closed_list: [THIRD, 2] kind: x" :unknown-fields :discard)))

(deftest text-has-limits
    (:suite text-format :claim "A text that is too long or nested too deeply is refused before it can do harm")
  (flet ((nested (depth name)
           (with-output-to-string (stream)
             (loop repeat depth do (write-string name stream) (write-char #\{ stream))
             (loop repeat depth do (write-char #\} stream)))))
    (expect (search "below {}" (text-of (nested 100 "below"))))
    (dolist (depth '(101 100000))
      (dolist (name '("below" "old" "or_else" "each"))
        (expect (eql 0 (search "The input exceeds the depth limit of 100" (text-of (nested depth name)))) name)))
    (expect (eql 0 (search "The input exceeds the depth limit" (text-of (nested 3 "below") :max-depth 2)))))
  (expect-equal "The input exceeds the size limit of 3 at line 1, column 1." (text-of "small: 1" :max-size 3))
  (expect-equal "small: 1" (text-of "small: 1" :max-size 8))
  (expect-equal "small: 1" (text-of "small: 1" :max-size nil)))

;;; Writing

(deftest text-layout
    (:suite text-format :claim "Each field has a line of its own, two spaces in for each message around it, or all share one")
  (let ((message (make-instance 'text-sample :small 1 :list '(1 -2)
                                             :below (make-instance 'text-sample
                                                                   :below (make-instance 'text-sample :flag nil)
                                                                   :cut (make-instance 'text-cut))
                                             :by-number (table 2 :first -1 :second))))
    (expect-equal (format nil "~{~A~%~}" '("small: 1" "list: 1" "list: -2" "below {" "  below {" "    flag: false"
                                           "  }" "  Cut {}" "}" "by_number {" "  key: -1" "  value: SECOND" "}"
                                           "by_number {" "  key: 2" "  value: FIRST" "}"))
                  (protocol-beta:encode-text message))
    (expect-equal "small: 1 list: 1 list: -2 below { below { flag: false } Cut {} } by_number { key: -1 value: SECOND } by_number { key: 2 value: FIRST }"
                  (protocol-beta:encode-text message :single-line t))
    (let ((*print-base* 2) (*print-radix* t) (*print-pretty* t) (*print-right-margin* 10))
      (expect-equal "small: 10 single: 1.5"
                    (protocol-beta:encode-text (make-instance 'text-sample :small 10 :single 1.5) :single-line t))))
  (expect-equal "" (protocol-beta:encode-text (make-instance 'text-sample)))
  (expect-equal "" (protocol-beta:encode-text (make-instance 'text-sample) :single-line t)))

(deftest text-strings-are-escaped
    (:suite text-format :claim "Strings keep their characters but for quotes, backslashes and control characters, and bytes only ASCII")
  (expect-equal (format nil "text: \"\\\"\\\\'\\000\\n\\r\\t\\0337\\177~C\"" (code-char 233))
                (protocol-beta:encode-text
                 (make-instance 'text-sample :text (map 'string #'code-char '(34 92 39 0 10 13 9 27 55 127 233)))
                 :single-line t))
  (expect-equal "loose: \"a\\377\" raw: \"\\\"\\\\'\\000\\n\\r\\t\\0337\\177\\351 ~\""
                (protocol-beta:encode-text
                 (make-instance 'text-sample :loose (octets 97 255) :raw (octets 34 92 39 0 10 13 9 27 55 127 233 32 126))
                 :single-line t)))

(deftest text-refuses-wrong-values
    (:suite text-format :claim "What a field can't hold is an ENCODE-ERROR that names the field")
  (flet ((problem (message &rest options)
           (handler-case (apply #'protocol-beta:encode-text message options)
             (protocol-beta:encode-error (condition)
               (format nil "~A~{ ~(~A~)~}" (protocol-beta::encode-error-reason condition)
                       (protocol-beta:encode-error-path condition))))))
    (loop for (initarg value expected) in
          `((:small "1" "signed integer of 32 bits small") (:large -1 "an unsigned integer of 64 bits large")
            (:single "a" "a real number") (:single ,(expt 10 50) "too large for its type single") (:flag 5 "T or NIL flag")
            (:text 5 "a string text") (:text ,(octets 255) "a string text") (:loose 5 "a string loose") (:raw "a" "a vector of octets raw")
            (:kind :other "a value of the enum") (:closed 9 "a value of the enum") (:list 5 "a sequence of values list")
            (:by-number 5 "a hash table by-number") (:by-number ,(table "a" :first) "signed integer of 32 bits by-number")
            (:by-name ,(table "a" 5) "a message of the class") (:below 5 "a message of the class")
            (:anything ,(make-instance 'google.protobuf:any :type-url "a/pb_test.TextSample" :value 5) "a vector of octets anything value")
            (:anything ,(make-instance 'google.protobuf:any :type-url 5) "a string anything type-url")
            ,@(when (code-char #xD800)
                `((:text ,(string (code-char #xD800)) "half of a surrogate pair text"))))
          do (expect (search expected (problem (make-instance 'text-sample initarg value))) (format nil "~S ~S" initarg value)))
    (expect-equal "a required field isn't set needed" (problem (make-instance 'strict)))
    (expect-equal "" (problem (make-instance 'strict) :check-required nil))
    (let ((message (make-instance 'text-sample :below (make-instance 'text-sample :below (make-instance 'text-sample)))))
      (expect-equal (format nil "below {~%  below {}~%}~%") (problem message :max-depth 2))
      (expect (search "nested deeper than the limit" (problem message :max-depth 1)))
      (setf (slot-value message 'below) message)
      (expect (search "nested deeper than the limit" (problem message))))
    (expect (search "nested deeper than the limit" (problem (make-instance 'text-sample :by-number (table 1 :first)) :max-depth 0)))
    ;; An Any that nests too deeply to be shown in full is shown as octets.
    (let ((any (make-instance 'text-sample :anything (protocol-beta:pack-any (make-instance 'text-sample :small 1)))))
      (expect (search "[type.googleapis.com" (problem any :max-depth 2)))
      (expect (search "type_url: " (problem any :max-depth 1)))))
  (expect-signals protocol-beta:missing-field (protocol-beta:decode-text 'strict ""))
  (expect (protocol-beta:decode-text 'strict "" :check-required nil))
  (expect-signals type-error (protocol-beta:encode-text 5))
  (expect-signals type-error (protocol-beta:encode-text (make-instance 'text-sample) :max-depth -1)))

(deftest text-unknown-fields
    (:suite text-format :claim "Unknown fields are written on request, by number, in a form for each wire type")
  (flet ((written (text &rest options)
           (apply #'protocol-beta:encode-text (decoded 'text-cut text) :unknown-fields t :single-line t options)))
    (expect-equal "" (protocol-beta:encode-text (decoded 'text-cut "28 07")))
    (loop for (octets expected) in
          '(("28 07" "5: 7") ("28 FF FF FF FF FF FF FF FF FF 01" "5: 18446744073709551615")
            ("2D 0A 00 00 FF" "5: 0xff00000a") ("29 01 00 00 00 00 00 00 80" "5: 0x8000000000000001")
            ("2A 02 41 FF" "5: \"A\\377\"") ("2A 00" "5: \"\"") ("2A 02 08 01" "5 { 1: 1 }")
            ("2B 08 01 33 34 2C 28 07" "5 { 1: 1 6 {} } 5: 7")
            ("0D 00 00 80 3F 28 07" "size: 1 5: 7"))
          do (expect-equal expected (written octets) :description octets))
    ;; Octets are taken for messages only so far, each time with the length of the rest.
    (let ((octets '()))
      (loop repeat 20
            do (setf octets (list* 42 (length octets) octets)))
      (let ((text (written (format nil "~{~2,'0X~^ ~}" octets))))
        (expect-equal 10 (count #\{ text))
        (expect (search "{ 5: \"" text)))
      (expect-equal 3 (count #\{ (written (format nil "~{~2,'0X~^ ~}" octets) :max-depth 3))))
    (expect-signals protocol-beta:encode-error (written "2B 2B 2C 2C" :max-depth 1))))

(deftest text-message-set
    (:suite text-format :claim "An extension of a MessageSet that its own type declares has the name of that type")
  (load-google "google/protobuf/test_messages_proto2.proto" "PROTOBUF-TEST-MESSAGES.PROTO2"
               "TEST-ALL-TYPES-PROTO2")
  (let* ((class (find-name "TEST-ALL-TYPES-PROTO2.MESSAGE-SET-CORRECT" "PROTOBUF-TEST-MESSAGES.PROTO2"))
         (name "protobuf_test_messages.proto2.TestAllTypesProto2.MessageSetCorrectExtension1")
         (text (format nil "[~A] { str: \"a\" }" name)))
    (dolist (input (list text (format nil "[~A.message_set_extension] { str: \"a\" }" name)))
      (expect-equal text (protocol-beta:encode-text (protocol-beta:decode-text class input) :single-line t)))
    (expect-signals protocol-beta:invalid-text (protocol-beta:decode-text class "[a.b] {}")))
  (let ((message (make-instance 'item-set)))
    (setf (protocol-beta:extension message 'as-sample) (make-instance 'sample))
    (expect-equal "[as_sample] {}" (protocol-beta:encode-text message :single-line t))))

(deftest reserved-names-are-checked
    (:suite text-format :claim "The reserved names of a class are strings, and those above it count too")
  (dolist (names '("old" (old) (5)))
    (expect-signals protocol-beta:invalid-field-definition
        (make-instance 'protocol-beta:message-class :name 'broken :direct-superclasses (list (find-class 'protocol-beta:message))
                                                    :reserved-names names)))
  (let ((class (make-instance 'protocol-beta:message-class :name 'under :direct-superclasses (list (find-class 'text-sample))
                                                           :reserved-names '("new"))))
    (expect-equal "" (protocol-beta:encode-text (protocol-beta:decode-text class "old: 1 new: 2"))))
  (expect (search "(:reserved-names \"gone\" \"away\")"
                  (string-downcase
                   (protocol-beta:schema-source
                    "gone.proto" :sources '(("gone.proto" "syntax = 'proto3'; message A { reserved 'gone', 'away'; }")))))))

;;; Everything together

(deftest random-messages-round-trip-in-text
    (:suite text-format :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "A message reads back from text as it was, and is written the same again")
  (with-factors ((message (random-messages)))
    (dolist (single-line '(nil t))
      (let* ((text (protocol-beta:encode-text message :check-required nil :single-line single-line))
             (again (protocol-beta:decode-text (class-of message) text :check-required nil)))
        (expect-equal text (protocol-beta:encode-text again :check-required nil :single-line single-line))
        ;; The text has only one NaN.
        (expect (or (search "nan" text)
                    (equalp (protocol-beta:encode-message message :check-required nil)
                            (protocol-beta:encode-message again :check-required nil))))))))

(deftest changed-text-only-signals-decode-error
    (:suite text-format :trials 1000 :evidence (:max-failure-rate 1/200)
     :claim "A text changed at random is decoded or refused with DECODE-ERROR")
  (with-factors ((message (random-messages)) (changes (list-of (unsigned 30) :min-length 1)))
    (let ((text (copy-seq (protocol-beta:encode-text message :check-required nil)))
          (chars "{}<>[]\"':,;\\xu0-.#/tfn1 a%"))
      (when (plusp (length text))
        (loop for change in changes
              do (setf (char text (mod change (length text)))
                       (char chars (mod (ash change -16) (length chars)))))
        (dolist (unknown-fields '(:error :discard))
          (handler-case (expect (protocol-beta:decode-text (class-of message) text
                                                           :unknown-fields unknown-fields))
            (protocol-beta:decode-error (condition)
              (expect (<= 0 (protocol-beta:decode-error-position condition) (length text)))
              (expect (plusp (length (princ-to-string condition)))))))))))

;;; Whatever a slot holds

(deftest wrong-values-are-encode-errors
    (:suite text-format :claim "Any value in any field is written or refused with ENCODE-ERROR, in every format")
  (let ((values (list nil t 5 -5 1.5 :x "a" "a/google.protobuf.Any" #(1 2) #("a" 5) '(1) (table) (table "a" 5) (table 5 :x)
                      (make-instance 'google.protobuf:value) (make-instance 'google.protobuf:empty)))
        (classes (append '(json-sample text-sample strict)
                         (loop for class being the hash-values of protocol-beta::*message-types* using (hash-key name)
                               when (eql 0 (search "google.protobuf." name))
                                 collect class))))
    (dolist (class classes)
      (loop for field across (protocol-beta::layout-fields
                              (protocol-beta::class-layout (protocol-beta::find-message-class class)))
            do (dolist (value values)
                 (let ((message (make-instance class)))
                   (setf (protocol-beta::field-value message field) value)
                   (dolist (encode (list #'protocol-beta:encode-message #'protocol-beta:encode-text
                                         (lambda (message) (protocol-beta:encode-json message :defaults t))))
                     (expect (typep (handler-case (funcall encode message)
                                      (protocol-beta:encode-error () "")
                                      (error (condition) condition))
                                    'vector)
                             (format nil "~S ~S ~S" class (protocol-beta::field-name field) value)))))))))
