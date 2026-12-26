;;;; t/json.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta-test)

(defsuite json :parent all
  :documentation "JSON, by Google's ProtoJSON format.")

(defun json-of (class json &rest options)
  "What the message of CLASS that JSON stands for encodes to, as a list, or the text of
the DECODE-ERROR."
  (handler-case (encoded (apply #'protocol-beta:decode-json class json options))
    (protocol-beta:decode-error (condition) (princ-to-string condition))))

(defun value-of (json)
  "What JSON, any value, is in Lisp, or the text of the DECODE-ERROR."
  (handler-case (protocol-beta:lisp-value (protocol-beta:decode-json 'google.protobuf:value json))
    (protocol-beta:decode-error (condition) (princ-to-string condition))))

(defun json-problem (message &rest options)
  "The reason of the ENCODE-ERROR that writing MESSAGE as JSON signals, or the JSON."
  (handler-case (apply #'protocol-beta:encode-json message options)
    (protocol-beta:encode-error (condition) (protocol-beta::encode-error-reason condition))))

;;; The syntax

(deftest json-is-strict
    (:suite json :claim "JSON is read by its grammar and nothing looser, and an error says where it is")
  (loop for (json expected) in
        `(("[1,]" "This isn't a number at line 1, column 4.")
          ("[1 2]" "Expected \",\" or \"]\" but found \"2\" at line 1, column 4.")
          ("{\"a\":1,}" "Expected a string but found \"}\" at line 1, column 8.")
          ("" "This isn't a number at line 1, column 1.")
          ("1 2" "There is \"2\" after the value at line 1, column 3.")
          ("nul" "Expected a value but found \"n\" at line 1, column 1.")
          ("True" "This isn't a number at line 1, column 1.")
          ("01" "This isn't a number at line 1, column 1.")
          ("1." "This isn't a number at line 1, column 1.")
          (".5" "This isn't a number at line 1, column 1.")
          ("+1" "This isn't a number at line 1, column 1.")
          ("1e" "This isn't a number at line 1, column 1.")
          ("-" "This isn't a number at line 1, column 1.")
          ("1x" "There is \"x\" after the value at line 1, column 2.")
          ("'a'" "This isn't a number at line 1, column 1.")
          ("\"a" "This string has no end at line 1, column 3.")
          ("\"a\\" "Expected an escape sequence but found the end at line 1, column 4.")
          ("\"\\x\"" "Expected an escape sequence but found \"x\" at line 1, column 3.")
          ("\"\\u12g4\"" "\"\\u\" needs four hexadecimal digits at line 1, column 6.")
          ("\"\\ud800\"" "This is half of a surrogate pair at line 1, column 8.")
          ("\"\\ud800\\n\"" "This is half of a surrogate pair at line 1, column 9.")
          ("\"\\ud800\\u0041\"" "This is half of a surrogate pair at line 1, column 14.")
          ;; CCL has no such characters.
          ,@(when (code-char #xD800)
              `((,(format nil "\"~C\"" (code-char #xD800))
                 "This string holds half of a surrogate pair at line 1, column 3.")
                (,(format nil "\"~C~C\"" (code-char #xD800) (code-char #xD800))
                 "This string holds half of a surrogate pair at line 1, column 4.")
                (,(format nil "\"~C\"" (code-char #xDC00))
                 "This string holds half of a surrogate pair at line 1, column 3.")))
          (,(format nil "\"\\u000~C\"" (code-char 1635)) "\"\\u\" needs four hexadecimal digits at line 1, column 7.")
          ("\"\\udc00\\ud800\"" "This is half of a surrogate pair at line 1, column 8.")
          ("/* 1 */ 1" "This isn't a number at line 1, column 1."))
        do (expect-equal expected (value-of json) :description json))
  (expect-equal "A string can't hold the character U+000A: write it as an escape sequence at line 2, column 5."
                (value-of (format nil "~% \"ab~%\"")))
  (expect-equal "This number has too many digits at line 1, column 1." (value-of (make-string 1001 :initial-element #\1))))

(deftest json-values-are-read
    (:suite json :claim "Every kind of value is read, with any white space around it, from a string or from octets")
  (expect (same-value-p (vector :null t nil 1d0 -1.5d-3 "a" (table "b" (vector) "" (table)))
                        (value-of (format nil "~C[null , true,false ,1e0,-15E-4,\"\\u0061\",~C{ \"b\" : [ ], \"\":{ } }~C]~%"
                                          (code-char 9) (code-char 13) #\Space))))
  (expect-equal (map 'string #'code-char '(34 92 47 8 12 10 13 9 233 #x20AC))
                (value-of "\"\\\"\\\\\\/\\b\\f\\n\\r\\t\\u00e9\\u20AC\""))
  ;; U+1F600, escaped, raw, and as octets
  (let ((octets #(240 159 152 128)))
    (expect-equal (coerce octets 'list) (coerce (utf-8 (value-of "\"\\uD83D\\ude00\"")) 'list))
    (expect-equal (value-of "\"\\uD83D\\ude00\"")
                  (value-of (concatenate 'vector #(34) octets #(34)))))
  (expect-signals protocol-beta:invalid-utf-8
      (protocol-beta:decode-json 'google.protobuf:value #(34 255 34)))
  (expect-equal "This key is here already at line 1, column 21." (value-of "{\"key\":1,\"k\\u0065y\":2}"))
  (expect-equal :-zero (let ((zero (value-of "-0.0")))
                         (if (eql (protocol-beta::double-bits zero) (ash 1 63)) :-zero zero))))

(deftest json-has-limits
    (:suite json :claim "JSON that is too long or nested too deeply is refused before it can do harm")
  (flet ((nested (depth)
           (concatenate 'string (make-string depth :initial-element #\[) (make-string depth :initial-element #\]))))
    (expect (vectorp (value-of (nested 100))))
    (expect-equal (nested 100) (protocol-beta:encode-json
                                (protocol-beta:decode-json 'google.protobuf:value (nested 100))))
    (expect-equal "The input exceeds the depth limit of 100 at line 1, column 102"
                  (subseq (value-of (nested 101)) 0 62))
    (expect-equal "The input exceeds the depth limit of 100 at line 1, column 102"
                  (subseq (value-of (nested 200000)) 0 62))
    ;; What is skipped counts too.
    (expect-signals protocol-beta:limit-exceeded
        (protocol-beta:decode-json 'sample (format nil "{\"x\":~A}" (nested 100)) :unknown-fields :discard))
    (expect-signals protocol-beta:limit-exceeded
        (protocol-beta:decode-json 'google.protobuf:value (nested 3) :max-depth 2)))
  (expect-equal "The input exceeds the size limit of 3 at line 1, column 1."
                (handler-case (protocol-beta:decode-json 'google.protobuf:value "1234" :max-size 3)
                  (protocol-beta:limit-exceeded (condition) (princ-to-string condition))))
  (expect (protocol-beta:decode-json 'google.protobuf:value "1234" :max-size 4))
  (expect (protocol-beta:decode-json 'google.protobuf:value "1234" :max-size nil))
  (expect-signals type-error (protocol-beta:decode-json 'google.protobuf:value 5))
  (expect-signals type-error (protocol-beta:decode-json 'google.protobuf:value "1" :unknown-fields :keep))
  ;; Exponents that no computer has room for
  (dolist (json '("1e999999999999" "-1e999999999999" "1e400"))
    (expect (search "out of range for the type double" (value-of json)) json))
  (expect-equal 0d0 (value-of "1e-999999999999"))
  (expect-equal 0d0 (value-of "0e999999999999")))

;;; Fields

(protocol-beta:ensure-enum 'json-kind '((:none 0) (:big-one 1) (:one 1) (:less -5))
                           :names '(("bigOne" :big-one) ("BIG" :big-one)))
(protocol-beta:ensure-enum 'json-closed '((:first 1) (:second 2)) :closed t)
(defun define-json-renamed ()
  "Define the enum JSON-RENAMED, whose values have names of their own in JSON."
  (protocol-beta:ensure-enum
   'json-renamed '((:none 0) (:big-one 1) (:one 1) (:quoted 2) (:six 6) (:same 7))
   :json-names '(("" :none) ("big one" :big-one) ("big one" :one)
                 ("a\"b" :quoted) ("6" :six) ("second" :six))))
(define-json-renamed)

(defclass json-sample (protocol-beta:message)
  ((small :initarg :small :number 1 :field-type :int32)
   (large-number :initarg :large-number :number 2 :field-type :uint64)
   (real-number :initarg :real-number :number 3 :field-type :float :json-name "@real")
   (text :initarg :text :number 4 :field-type :string)
   (raw :initarg :raw :number 5 :field-type :bytes)
   (kind :initarg :kind :number 6 :field-type json-kind)
   (closed :initarg :closed :number 7 :field-type json-closed)
   (list :initarg :list :number 8 :field-type :sint64 :label :repeated)
   (kinds :initarg :kinds :number 9 :field-type json-kind :label :repeated)
   (by-flag :initarg :by-flag :number 10 :field-type (:map :bool json-kind))
   (by-number :initarg :by-number :number 11 :field-type (:map :int32 json-sample))
   (either :initarg :either :number 12 :field-type :int32 :oneof choice)
   (or-else :initarg :or-else :number 13 :field-type json-sample :oneof choice)
   (flag :initarg :flag :number 14 :field-type :bool :presence :implicit)
   (nothing :initarg :nothing :number 15 :field-type google.protobuf:null-value)
   (anything :initarg :anything :number 16 :field-type google.protobuf:value)
   (when-made :initarg :when-made :number 17 :field-type google.protobuf:timestamp)
   (loose :initarg :loose :number 18 :field-type :string :verify-utf-8 nil)
   (renamed :initarg :renamed :number 19 :field-type json-renamed :label :repeated))
  (:metaclass protocol-beta:message-class)
  (:schema-name "pb_test.JsonSample")
  (:documentation "A message with fields of every kind that JSON treats in its own way."))

(protocol-beta:ensure-extension 'json-note 'json-sample :number 100 :field-type :string
                                                        :schema-name "pb_test.note")

(deftest json-fields
    (:suite json :claim "Fields are read by either of their names and written by the one asked for, in order of number")
  (let ((message (make-instance 'json-sample :large-number 5 :real-number 1.5 :small -1)))
    (setf (protocol-beta:extension message 'json-note) "hi")
    (expect-equal "{\"small\":-1,\"largeNumber\":\"5\",\"@real\":1.5,\"[pb_test.note]\":\"hi\"}"
                  (protocol-beta:encode-json message))
    (expect-equal "{\"small\":-1,\"large_number\":\"5\",\"real_number\":1.5,\"[pb_test.note]\":\"hi\"}"
                  (protocol-beta:encode-json message :schema-names t))
    (dolist (names '(nil t))
      (expect (same-message-p message (protocol-beta:decode-json
                                       'json-sample (protocol-beta:encode-json message :schema-names names))))))
  (expect-equal '(8 1) (json-of 'json-sample "{\"\\u0073mall\":1}"))
  (loop for (json problem) in
        '(("{\"other\":1}" "There is no field \"other\"")
          ("{\"realNumber\":1}" "There is no field \"realNumber\"")
          ("{\"[small]\":1}" "There is no field \"[small]\"")
          ("{\"json-note\":1}" "There is no field \"json-note\"")
          ("{\"\":1}" "There is no field \"\"")
          ("{\"small\":1,\"small\":2}" "The field small has a value already")
          ("{\"largeNumber\":1,\"large_number\":2}" "The field large_number has a value already")
          ("{\"either\":1,\"orElse\":{}}"
           "The field or_else or another member of its oneof has a value already")
          ("[]" "Expected \"{\" but found \"[\"") ("null" "Expected \"{\" but found \"n\""))
        do (expect (search problem (json-of 'json-sample json)) (json-of 'json-sample json)))
  (expect-equal '(8 1) (json-of 'json-sample "{\"other\":[{\"a\":[1,true,false,null,\"\"]}],\"small\":1}"
                                :unknown-fields :discard))
  (expect-equal "The enum" (subseq (json-of 'json-sample "{\"orElse\":{\"closed\":3}}") 0 8))
  (expect (search " in field or-else.closed." (json-of 'json-sample "{\"orElse\":{\"closed\":3}}"))))

(deftest json-null
    (:suite json :claim "Null leaves a field unset, but for the two types that it is a value of, and is no element")
  (expect-equal '() (json-of 'json-sample "{\"small\":null,\"list\":null,\"byFlag\":null,\"orElse\":null,\"whenMade\":null,\"small\":null}"))
  (expect-equal '(96 1) (json-of 'json-sample "{\"orElse\":null,\"either\":1}"))
  (expect-equal '(120 0 130 1 2 8 0) (json-of 'json-sample "{\"nothing\":null,\"anything\":null}"))
  (expect-equal "{\"nothing\":null,\"anything\":null}"
                (protocol-beta:encode-json (decoded 'json-sample "78 00 82 01 02 08 00")))
  (dolist (json '("{\"list\":[null]}" "{\"byNumber\":{\"1\":null}}" "{\"kinds\":[null]}"))
    (expect (stringp (json-of 'json-sample json)) json)))

(deftest json-numbers
    (:suite json :claim "A number is read exactly, in quotes or not, and refused if its field can't hold it")
  (loop for (json expected) in '(("5" (8 5)) ("\"5\"" (8 5)) ("5.0" (8 5)) ("50e-1" (8 5)) ("\"0.5e1\"" (8 5))
                                 ("-0" (8 0)) ("2147483647" (8 255 255 255 255 7))
                                 ("2.147483647e9" (8 255 255 255 255 7))
                                 ("2147483648" "out of range for the type int32")
                                 ("0.5" "The type int32 needs an integer")
                                 ("\" 5\"" "This string doesn't hold a number")
                                 ("\"5 \"" "This string doesn't hold a number")
                                 ("\"\"" "This string doesn't hold a number")
                                 ("\"0x5\"" "This string doesn't hold a number")
                                 ("\"NaN\"" "This string doesn't hold a number")
                                 ("1e999999999" "out of range")
                                 ("true" "This isn't a number"))
        for got = (json-of 'json-sample (format nil "{\"small\":~A}" json))
        do (if (stringp expected)
               (expect (and (stringp got) (search expected got)) (format nil "~A: ~A" json got))
               (expect-equal expected got :description json)))
  (expect-equal '(16 255 255 255 255 255 255 255 255 255 1)
                (json-of 'json-sample "{\"largeNumber\":18446744073709551615}"))
  (expect (stringp (json-of 'json-sample "{\"largeNumber\":-1}")))
  (loop for (json . octets) in '(("1.5" 0 0 192 63) ("\"1.5\"" 0 0 192 63) ("\"Infinity\"" 0 0 128 127)
                                 ("\"-Infinity\"" 0 0 128 255) ("\"NaN\"" 0 0 192 127) ("-0" 0 0 0 128)
                                 ("3.4028235e38" 255 255 127 127) ("1e-50" 0 0 0 0))
        do (expect-equal (cons 29 octets) (json-of 'json-sample (format nil "{\"@real\":~A}" json))
                         :description json))
  (dolist (json '("3.5e38" "\"infinity\"" "\"1e999999\"" "Infinity" "NaN"))
    (expect (stringp (json-of 'json-sample (format nil "{\"@real\":~A}" json))) json)))

(deftest json-enums
    (:suite json :claim "An enum is read by any of its names or its number, and written by its first name or its number")
  (loop for (json . value) in '(("\"bigOne\"" . 1) ("\"BIG\"" . 1) ("\"ONE\"" . 1) ("1" . 1) ("\"1\"" . 1)
                                ("7" . 7) ("\"NONE\"" . 0))
        do (expect-equal (list 48 value) (json-of 'json-sample (format nil "{\"kind\":~A}" json))
                         :description json))
  (dolist (json '("\"BIG_ONE\"" "\"bigone\"" "\"\"" "true" "1.5" "\"1.5\"" "4294967297"))
    (expect (stringp (json-of 'json-sample (format nil "{\"kind\":~A}" json))) json))
  (flet ((written (&rest arguments)
           (apply #'protocol-beta:encode-json (make-instance 'json-sample :kinds '(:big-one :one 1 :less 7))
                  arguments)))
    (expect-equal "{\"kinds\":[\"bigOne\",\"ONE\",\"bigOne\",\"LESS\",7]}" (written))
    (expect-equal "{\"kinds\":[1,1,1,-5,7]}" (written :numeric-enums t)))
  ;; What an enum doesn't have is left out if unknown fields are.
  (expect-equal '(74 2 1 0 82 4 8 1 16 0)
                (json-of 'json-sample "{\"kind\":\"X\",\"closed\":9,\"kinds\":[1,\"X\",0],\"byFlag\":{\"true\":0,\"false\":\"X\"}}"
                         :unknown-fields :discard))
  (expect (stringp (json-of 'json-sample "{\"closed\":9}"))))

(deftest json-has-its-own-enum-names
    (:suite json :claim "JSON writes the names that an enum has only there and reads those and the others, and text keeps to the others")
  ;; Fields keep the enum when it is defined again.
  (define-json-renamed)
  (let* ((renamed-values '(:none :big-one :one :quoted :six :same 6 8))
         (message (make-instance 'json-sample :renamed renamed-values))
         (json "{\"renamed\":[\"\",\"big one\",\"big one\",\"a\\\"b\",\"6\",\"SAME\",\"6\",8]}"))
    (expect-equal json (protocol-beta:encode-json message))
    (expect-equal "{\"renamed\":[0,1,1,2,6,7,6,8]}" (protocol-beta:encode-json message :numeric-enums t))
    (expect (same-message-p (protocol-beta:decode-json 'json-sample json)
                            (protocol-beta:decode-message 'json-sample (protocol-beta:encode-message message))))
    (expect-equal '(:none :big-one :big-one)
                  (coerce (subseq (slot-value (protocol-beta:decode-json 'json-sample json) 'renamed) 0 3) 'list))
    (expect-equal "renamed: BIG_ONE renamed: ONE"
                  (string-right-trim " " (protocol-beta:encode-text
                                         (make-instance 'json-sample :renamed '(:big-one :one))
                                         :single-line t)))
    (expect-signals protocol-beta:decode-error (protocol-beta:decode-text 'json-sample "renamed: \"big one\"")))
  (loop for (json . value) in '(("\"NONE\"" . 0) ("\"\"" . 0) ("\"BIG_ONE\"" . 1) ("\"ONE\"" . 1)
                                ("\"second\"" . 6) ("\"6\"" . 6) ("\"7\"" . 7))
        do (expect-equal (list 154 1 1 value) (json-of 'json-sample (format nil "{\"renamed\":[~A]}" json))
                         :description json))
  (dolist (json '("\"Big one\"" "\" \"" "\"Second\""))
    (expect (stringp (json-of 'json-sample (format nil "{\"renamed\":[~A]}" json))) json)))

(deftest json-lists-and-maps
    (:suite json :claim "Lists and maps are read and written with the keys of maps in quotes and sorted")
  (let ((message (make-instance 'json-sample :list '(1 -2) :by-flag (table t :none nil :less)
                                             :by-number (table 10 (make-instance 'json-sample :flag t)
                                                               -9 (make-instance 'json-sample))))
        (json "{\"list\":[\"1\",\"-2\"],\"byFlag\":{\"false\":\"LESS\",\"true\":\"NONE\"},\"byNumber\":{\"-9\":{},\"10\":{\"flag\":true}}}"))
    (expect-equal json (protocol-beta:encode-json message))
    (expect (same-message-p message (protocol-beta:decode-json 'json-sample json))))
  (dolist (json '("{\"list\":1}" "{\"list\":[[1]]}" "{\"byFlag\":[]}" "{\"byFlag\":{\"True\":0}}"
                  "{\"byNumber\":{\"1.5\":{}}}" "{\"byNumber\":{\"1\":{},\"1.0\":{}}}" "{\"byNumber\":{\"a\":{}}}"
                  "{\"byNumber\":{1:{}}}"))
    (expect (stringp (json-of 'json-sample json)) json)))

(deftest json-defaults
    (:suite json :claim "Fields that can't tell whether they are set are written on request, and no others")
  (expect-equal "{}" (protocol-beta:encode-json (make-instance 'json-sample)))
  (expect-equal "{\"small\":0,\"list\":[],\"kinds\":[],\"byFlag\":{},\"byNumber\":{},\"flag\":false,\"renamed\":[]}"
                (protocol-beta:encode-json (make-instance 'json-sample :small 0) :defaults t))
  (expect-equal "{\"number\":0,\"text\":\"\",\"raw\":\"\",\"flag\":true,\"twice\":0,\"shade\":\"NONE\"}"
                (protocol-beta:encode-json (make-instance 'implicit :flag t) :defaults t)))

(deftest json-refuses-wrong-values
    (:suite json :claim "What a field can't hold or JSON can't show is an ENCODE-ERROR that names the field")
  (loop for (initarg value problem) in
        `((:small "1" "signed integer of 32 bits") (:small ,(ash 1 31) "signed integer of 32 bits")
          (:large-number -1 "an unsigned integer of 64 bits") (:real-number "a" "a real number")
          (:real-number ,(expt 10 50) "too large") (:text 5 "a string") (:text ,(octets 255) "a string")
          (:loose ,(octets 255) "a string, because JSON is UTF-8")
          ,@(when (code-char #xD800)
              `((:text ,(string (code-char #xD800)) "half of a surrogate pair")))
          (:raw "a" "a vector of octets")
          (:kind :other "a value of the enum") (:closed 9 "a value of the enum") (:list 5 "a sequence")
          (:list "ab" "a sequence") (:by-flag 5 "a hash table") (:by-flag ,(table 5 :none) "T or NIL")
          (:by-number ,(table "a" (make-instance 'json-sample)) "signed integer")
          (:or-else ,(make-instance 'sample) "a message of the class") (:flag 5 "T or NIL")
          (:anything ,(make-instance 'google.protobuf:value) "a Value has to hold something")
          (:anything ,(protocol-beta:wrap-value 'google.protobuf:value :nan) "an infinity or a NaN")
          (:when-made ,(make-instance 'google.protobuf:timestamp :nanos -1) "nanoseconds"))
        do (expect (search problem (json-problem (make-instance 'json-sample initarg value)))
                   (format nil "~S ~S" initarg value)))
  (expect (search "another member of the oneof"
                  (json-problem (let ((message (make-instance 'json-sample :either 1)))
                                  (setf (slot-value message 'or-else) (make-instance 'json-sample))
                                  message))))
  (expect-equal "a required field isn't set" (json-problem (make-instance 'strict)))
  (expect-equal "{}" (json-problem (make-instance 'strict) :check-required nil))
  (expect-equal '(or-else small)
                (handler-case (protocol-beta:encode-json
                               (make-instance 'json-sample :or-else (make-instance 'json-sample :small "x")))
                  (protocol-beta:encode-error (condition) (protocol-beta:encode-error-path condition))))
  (expect-signals protocol-beta:missing-field (protocol-beta:decode-json 'strict "{}"))
  (expect (protocol-beta:decode-json 'strict "{}" :check-required nil))
  (expect-signals type-error (protocol-beta:encode-json 5))
  ;; Three objects where two may nest
  (let ((message (make-instance 'json-sample
                                :or-else (make-instance 'json-sample :or-else (make-instance 'json-sample)))))
    (expect-equal "{\"orElse\":{\"orElse\":{}}}" (json-problem message :max-depth 3))
    (expect (search "nested deeper than the limit" (json-problem message :max-depth 2)))
    (expect (search "nested deeper than the limit"
                    (json-problem (make-instance 'json-sample :list '(1)) :max-depth 1))))
  ;; A message that contains itself
  (let ((message (make-instance 'json-sample)))
    (setf (slot-value message 'or-else) message)
    (expect (search "nested deeper than the limit" (json-problem message)))))

(deftest json-strings-are-escaped
    (:suite json :claim "Quotes, backslashes and control characters are written as escape sequences, and nothing else")
  (let ((text (map 'string #'code-char '(34 92 0 10 31 127 47 233 32 #x2028))))
    (expect-equal (format nil "\"\\\"\\\\\\u0000\\u000a\\u001f\\u007f/~C ~C\"" (code-char 233) (code-char #x2028))
                  (protocol-beta:encode-json (protocol-beta:wrap-value 'google.protobuf:string-value text)))
    (expect-equal text (value-of (protocol-beta:encode-json
                                  (protocol-beta:wrap-value 'google.protobuf:string-value text)))))
  ;; Two halves of a pair are one character where the Lisp has it.  CCL has no halves.
  (when (code-char #xD800)
    (expect-equal (value-of "\"a\\ud83d\\ude00b\"")
                  (value-of (protocol-beta:encode-json
                             (protocol-beta:wrap-value 'google.protobuf:string-value
                                                       (map 'string #'code-char '(97 #xD83D #xDE00 98))))))))

;;; Numbers as text

(deftest floats-have-the-fewest-digits
    (:suite json :claim "A float is written with the fewest digits that read back as the same bits")
  (flet ((single (bits)
           (with-output-to-string (stream)
             (protocol-beta::write-float-bits protocol-beta::*single-format* bits stream)))
         (double (bits)
           (with-output-to-string (stream)
             (protocol-beta::write-float-bits protocol-beta::*double-format* bits stream))))
    ;; Known hard cases: the ends of the range, powers of two, and ties
    (loop for (bits expected) in '((#x3FB999999999999A "0.1") (#x7FEFFFFFFFFFFFFF "1.7976931348623157e+308")
                                   (1 "5e-324") (#x0010000000000000 "2.2250738585072014e-308")
                                   (#x000FFFFFFFFFFFFF "2.225073858507201e-308")
                                   (#x4340000000000000 "9007199254740992") (#x4340000000000001 "9007199254740994")
                                   (#x444B1AE4D6E2EF50 "1e+21") (#x444B1AE4D6E2EF4F "999999999999999900000")
                                   (#x3E7AD7F29ABCAF48 "1e-7") (#x3EB0C6F7A0B5ED8D "0.000001")
                                   (#x44B52D02C7E14AF6 "1e+23") (#x44B52D02C7E14AF7 "1.0000000000000001e+23")
                                   (#x8000000000000000 "-0") (#xBFF8000000000000 "-1.5") (0 "0")
                                   (#x7E90000000000000 "4.2860344287450693e+301")
                                   (#x40F86A0000000000 "100000") (#x4058F00000000000 "99.75"))
          do (expect-equal expected (double bits)))
    (loop for (bits expected) in '((#x3DCCCCCD "0.1") (#x7F7FFFFF "3.4028235e+38") (1 "1e-45")
                                   (#x00800000 "1.1754944e-38") (#x4B800000 "16777216") (#x3F800001 "1.0000001"))
          do (expect-equal expected (single bits)))))

(deftest floats-read-back
    (:suite json :trials 2000 :evidence (:max-failure-rate 1/200)
     :claim "The digits of a float read back as its bits, and one digit fewer doesn't")
  (with-factors ((bits (unsigned 64)))
    (loop for (format size to-bits) in (list (list protocol-beta::*double-format* 64 #'protocol-beta::double-bits)
                                             (list protocol-beta::*single-format* 32 #'protocol-beta::single-bits))
          for magnitude = (ldb (byte (1- size) 0) bits)
          do (when (and (plusp magnitude) (eq :finite (protocol-beta::classify-bits format magnitude)))
               (multiple-value-bind (digits power) (protocol-beta::float-digits-in format magnitude)
                 (flet ((read-back (digits)
                          (funcall to-bits (* digits (expt 10 (- power (length (princ-to-string digits))))))))
                   (let ((number (parse-integer digits)))
                     (expect-equal magnitude (funcall to-bits (* number (expt 10 (- power (length digits))))))
                     (when (> (length digits) 1)
                       (let ((shorter (floor number 10)))
                         (expect (/= magnitude (or (read-back shorter) -1)))
                         (expect (/= magnitude
                                     (or (funcall to-bits (* (1+ shorter) (expt 10 (- power (1- (length digits))))))
                                         -1))))))))))))

;;; Forms of strings

(deftest base-64-round-trips
    (:suite json :trials 300 :claim "Octets come back from base 64, in either set of digits, with padding or without")
  (with-factors ((octets (octet-vectors 40)))
    (let* ((text (with-output-to-string (stream) (protocol-beta::write-base-64 octets stream)))
           (safe (substitute #\_ #\/ (substitute #\- #\+ text))))
      (expect (zerop (mod (length text) 4)))
      (dolist (form (list text safe (string-right-trim "=" text) (string-right-trim "=" safe)))
        (expect (equalp octets (protocol-beta::parse-base-64 form)))))))

(deftest base-64-is-checked
    (:suite json :claim "What isn't base 64 is refused, and known texts are right")
  (loop for (text . octets) in '(("" ) ("Zg==" 102) ("Zm8=" 102 111) ("Zm9v" 102 111 111) ("+/-_" 251 255 191))
        do (expect (equalp (coerce octets 'vector) (protocol-beta::parse-base-64 text)) text))
  (dolist (text (list "A" "AAAAA" "A===" "=" "====" "AA=A" "AA=" "AAA==" "A A=" "AA==AA==" "AAA*"
                      (map 'string #'code-char '(65 65 65 65345))))
    (expect-equal nil (protocol-beta::parse-base-64 text) :description text))
  (expect (search "This string isn't in base 64" (json-of 'json-sample "{\"raw\":\"?\"}"))))

(deftest json-timestamps
    (:suite json :trials 300 :claim "Every Timestamp is written as RFC 3339 has it and reads back")
  (with-factors ((seconds (unsigned 39)) (nanoseconds (unsigned 30)))
    (let ((seconds (- (mod seconds 315537897600) 62135596800)) (nanoseconds (mod nanoseconds 1000000000)))
      (let ((text (with-output-to-string (stream)
                    (protocol-beta::write-timestamp seconds nanoseconds stream))))
        (expect (= (list-length (multiple-value-list (protocol-beta::parse-timestamp text))) 2))
        (expect-equal (list seconds nanoseconds)
                      (multiple-value-list (protocol-beta::parse-timestamp text)))
        ;; Where the standard's calendar reaches, it is the same one.
        (when (>= (+ seconds 2208988800) 0)
          (multiple-value-bind (second minute hour day month year)
              (decode-universal-time (+ seconds 2208988800) 0)
            (expect-equal (format nil "~4,'0D-~2,'0D-~2,'0DT~2,'0D:~2,'0D:~2,'0D" year month day hour minute second)
                          (subseq text 0 19))))))))

(deftest json-times-are-checked
    (:suite json :claim "Times and durations are read with zones and fractions, and refused in any other form")
  (flet ((time-of (text)
           (multiple-value-list (protocol-beta::parse-timestamp text)))
         (duration-of (text)
           (multiple-value-list (protocol-beta::parse-duration text))))
    (loop for (text . expected) in '(("1970-01-01T00:00:00Z" 0 0) ("0001-01-01T00:00:00Z" -62135596800 0)
                                     ("9999-12-31T23:59:59.999999999Z" 253402300799 999999999)
                                     ("1970-01-01T08:00:01+08:00" 1 0) ("1969-12-31T16:00:01.5-08:00" 1 500000000)
                                     ("2000-02-29T00:00:00Z" 951782400 0) ("1970-01-01T00:00:00.000000001Z" 0 1))
          do (expect-equal expected (time-of text) :description text))
    (dolist (text '("" "1970-01-01" "1970-01-01T00:00:00" "1970-01-01t00:00:00Z" "1970-01-01T00:00:00z"
                    "1970-01-01 00:00:00Z" "1970-13-01T00:00:00Z" "1970-00-01T00:00:00Z" "1900-02-29T00:00:00Z"
                    "1970-01-00T00:00:00Z" "1970-01-01T24:00:00Z" "1970-01-01T00:60:00Z" "1970-01-01T00:00:60Z"
                    "1970-01-01T00:00:00+0800" "1970-01-01T00:00:00+24:00" "1970-01-01T00:00:00+00:60"
                    "1970-01-01T00:00:00.Z" "1970-01-01T00:00:00.1234567890Z" "1970-01-01T00:00:00ZZ"
                    "0000-01-01T00:00:00Z" "19700-01-01T00:00:00Z" "+970-01-01T00:00:00Z" "1970-01-01T00:00:00*08:00" "1970-01-01T00:00:00.5"))
      (expect-equal '(nil) (time-of text) :description text))
    (loop for (text . expected) in '(("1s" 1 0) ("-1.5s" -1 -500000000) ("0.000000001s" 0 1) ("-0.1s" 0 -100000000)
                                     ("007s" 7 0))
          do (expect-equal expected (duration-of text) :description text))
    (dolist (text '("" "1" "s" "1 s" ".5s" "1.s" "1.0000000000s" "+1s" "--1s" "1ss" "1.5" "1234567890123s"))
      (expect-equal '(nil) (duration-of text) :description text)))
  (loop for (class json problem) in '((google.protobuf:timestamp "\"x\"" "This isn't how a Timestamp is written")
                                      (google.protobuf:duration "\"x\"" "This isn't how a Duration is written")
                                      (google.protobuf:duration "5" "Expected a string")
                                      (google.protobuf:duration "\"315576000001s\"" "This is out of range")
                                      (google.protobuf:timestamp "\"0001-01-01T00:00:00+00:01\"" "This is out of range"))
        do (expect (search problem (json-of class json)) json)))

(deftest json-durations
    (:suite json :claim "A fraction of a second has 3, 6 or 9 digits, or none")
  (loop for (value expected) in '((1 "\"1s\"") (-1/2 "\"-0.500s\"") (1/1000000 "\"0.000001s\"")
                                  (3000000001/1000000000 "\"3.000000001s\"") (0 "\"0s\""))
        do (expect-equal expected (protocol-beta:encode-json
                                   (protocol-beta:wrap-value 'google.protobuf:duration value)))))

(deftest json-field-masks
    (:suite json :claim "A FieldMask is its paths in lowerCamelCase, and one that wouldn't come back is refused")
  (loop for (json . paths) in '(("\"\"") ("\"a\"" "a") ("\"fooBar.b1,c\"" "foo_bar.b1" "c"))
        for message = (protocol-beta:decode-json 'google.protobuf:field-mask json)
        do (expect-equal paths (protocol-beta:lisp-value message))
           (expect-equal json (protocol-beta:encode-json message)))
  (dolist (json '("\"foo_bar\"" "\"a b\"" "[]" "\",\"" "\"a,\""))
    (expect (stringp (json-of 'google.protobuf:field-mask json)) json))
  (dolist (path '("" "fooBar" "foo__bar" "foo_3" "foo_" "a-b"))
    (expect-equal "JSON can't show this path of a FieldMask"
                  (json-problem (protocol-beta:wrap-value 'google.protobuf:field-mask (list path))))))

(deftest json-any
    (:suite json :claim "An Any is its message with an @type, wherever that stands, and has to be of a known type")
  (let* ((message (make-instance 'json-sample :small 5))
         (any (protocol-beta:pack-any message))
         (json "{\"@type\":\"type.googleapis.com/pb_test.JsonSample\",\"small\":5}"))
    (expect-equal json (protocol-beta:encode-json any))
    (dolist (text (list json "{ \"small\": 5, \"@type\": \"type.googleapis.com/pb_test.JsonSample\" }"))
      (expect (same-message-p any (protocol-beta:decode-json 'google.protobuf:any text))))
    ;; An Any inside an Any, and one with a form of its own
    (let ((outer (protocol-beta:pack-any any)))
      (expect-equal (format nil "{\"@type\":\"type.googleapis.com/google.protobuf.Any\",\"value\":~A}" json)
                    (protocol-beta:encode-json outer))
      (expect (same-message-p outer (protocol-beta:decode-json 'google.protobuf:any
                                                               (protocol-beta:encode-json outer))))))
  (expect-equal "{\"@type\":\"type.googleapis.com/google.protobuf.Empty\"}"
                (protocol-beta:encode-json (protocol-beta:pack-any (make-instance 'google.protobuf:empty))))
  (expect-equal "{}" (protocol-beta:encode-json (protocol-beta:decode-json 'google.protobuf:any "{}")))
  (loop for (json problem) in
        '(("{\"a\":1}" "This Any has no \"@type\"") ("{\"@type\":5}" "Expected a string")
          ("{\"@type\":\"\"}" "There is no message class for the type URL \"\"")
          ("{\"@type\":\"pb_test.JsonSample\"}" "There is no message class")
          ("{\"@type\":\"a/pb_test.Nowhere\"}" "There is no message class")
          ("{\"@type\":\"a/google.protobuf.Duration\"}" "This Any has no \"value\"")
          ("{\"@type\":\"a/google.protobuf.Duration\",\"value\":\"1s\",\"value\":\"1s\"}" "has only \"@type\"")
          ("{\"@type\":\"a/google.protobuf.Duration\",\"seconds\":1}" "has only \"@type\"")
          ("{\"@type\":\"a/pb_test.JsonSample\",\"@type\":\"a/pb_test.JsonSample\"}" "a second \"@type\"")
          ("{\"@type\":\"a/pb_test.JsonSample\",\"other\":1}" "There is no field \"other\""))
        do (expect (search problem (json-of 'google.protobuf:any json)) (json-of 'google.protobuf:any json)))
  (expect (search "it can't be unpacked: There is no message class"
                  (json-problem (make-instance 'google.protobuf:any :type-url "a/pb_test.Nowhere"))))
  (expect (search "it can't be unpacked: The input ends inside a value"
                  (json-problem (make-instance 'google.protobuf:any :type-url "a/pb_test.JsonSample"
                                                                    :value (octets 8))))))

;;; Everything together

(defun unshown-field (message)
  "The name of a field of MESSAGE that JSON can't show, or NIL."
  (handler-case (progn (protocol-beta:encode-json message) nil)
    (protocol-beta:encode-error (condition) (first (protocol-beta:encode-error-path condition)))))

(defun json-messages ()
  "A generator of random messages that JSON can show.  Google's own types have values
that it can't, so fields with those are left out."
  (make-generator (lambda (prng)
                    (loop with message = (draw (random-messages) prng)
                          for name = (unshown-field message)
                          while name
                          do (protocol-beta:clear-field message name)
                          finally (return message)))
                  "messages that JSON can show"))

(deftest random-messages-round-trip-in-json
    (:suite json :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "A message that JSON can show reads back as it was, and is written the same again")
  (with-factors ((message (json-messages)))
    (let* ((json (protocol-beta:encode-json message))
           (again (protocol-beta:decode-json (class-of message) json)))
      (expect-equal json (protocol-beta:encode-json again))
      ;; JSON has only one NaN.
      (expect (or (search "NaN" json)
                  (equalp (protocol-beta:encode-message message)
                          (protocol-beta:encode-message again))))
      (dolist (options '((:schema-names t) (:numeric-enums t) (:defaults t)))
        (expect-equal json (protocol-beta:encode-json
                            (protocol-beta:decode-json (class-of message)
                                                       (apply #'protocol-beta:encode-json message options))))))))

(deftest changed-json-only-signals-decode-error
    (:suite json :trials 1000 :evidence (:max-failure-rate 1/200)
     :claim "JSON changed at random is decoded or refused with DECODE-ERROR")
  (with-factors ((message (json-messages)) (changes (list-of (unsigned 30) :min-length 1)))
    (let ((json (copy-seq (protocol-beta:encode-json message)))
          (chars "{}[]\",:\\u0e+-.tfn1 a@"))
      (loop for change in changes
            do (setf (char json (mod change (length json)))
                     (char chars (mod (ash change -16) (length chars)))))
      (dolist (unknown-fields '(:error :discard))
        (handler-case (expect (protocol-beta:decode-json (class-of message) json
                                                         :unknown-fields unknown-fields))
          (protocol-beta:decode-error (condition)
            (expect (<= 0 (protocol-beta:decode-error-position condition) (length json)))
            (expect (plusp (length (princ-to-string condition))))))))))
