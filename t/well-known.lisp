;;;; t/well-known.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta-test)

;;; Google's well-known types: the classes that come with the library, and what
;;; their messages mean in Lisp.

(defsuite well-known :parent all
  :documentation "Google's well-known types.")

;;; The classes

(defun well-known-source ()
  "What src/well-known-types.lisp should be: the source of Google's schemas after a
header that keeps their notice."
  (let* ((names protocol-beta::*shipped-files*)
         (source (let ((protocol-beta::*shipped-files* '()))
                   (protocol-beta:schema-source
                    "all.proto" :directories '()
                                :sources (list (list "all.proto"
                                                     (format nil "syntax = 'proto3';~{import '~A';~}"
                                                             names)))))))
    (format nil ";;;; src/well-known-types.lisp~2%;;;; Google's well-known types.  t/tools/write-well-known-types.lisp makes this file~%;;;; from the schemas in proto/google/protobuf/; change that instead of this.~2%;;;; The documentation is Google's, Copyright 2008 Google Inc., under the licence in~%;;;; proto/LICENSE.~2%~A"
            (subseq source (search "(in-package" source)))))

(deftest shipped-classes-are-current
    (:suite well-known :claim "src/well-known-types.lisp is what SCHEMA-SOURCE makes of the schemas that come with the library")
  (let ((path (asdf:system-relative-pathname "protocol-beta" "src/well-known-types.lisp")))
    (expect (string= (well-known-source)
                     (remove #\Return (uiop:read-file-string
                                       path :external-format uiop:*utf-8-external-format*))))))

(deftest schema-names-find-classes
    (:suite well-known :claim "A message class is found by the full name that its schema gives it, whatever its package")
  (expect-equal (find-class 'google.protobuf:any) (protocol-beta:find-message-type "google.protobuf.Any"))
  (expect-equal nil (protocol-beta:find-message-type "google.protobuf.any"))
  (expect-signals type-error (protocol-beta:find-message-type 'google.protobuf:any))
  (load-text "package pb_test.names; message Outer { message Inner { } }" :packages '(("pb_test.names" #:pb-test.other)))
  (let ((class (find-class (find-name "OUTER.INNER" "PB-TEST.OTHER"))))
    (expect-equal class (protocol-beta:find-message-type "pb_test.names.Outer.Inner"))
    (dolist (it (list class (class-name class) (make-instance class)))
      (expect-equal "pb_test.names.Outer.Inner" (protocol-beta:message-type-name it))))
  (expect-equal nil (protocol-beta:message-type-name 'sample))
  (expect-signals type-error (protocol-beta:message-type-name 'string))
  ;; A class that gets another name loses the old one.
  (flet ((define (name)
           (eval `(defclass renamed-type (protocol-beta:message) ()
                    (:metaclass protocol-beta:message-class)
                    ,@(when name `((:schema-name ,name)))))))
    (let ((class (define "pb_test.First")))
      (expect-equal class (protocol-beta:find-message-type "pb_test.First"))
      (define "pb_test.Second")
      (expect-equal nil (protocol-beta:find-message-type "pb_test.First"))
      (expect-equal class (protocol-beta:find-message-type "pb_test.Second"))
      (expect-signals protocol-beta:invalid-field-definition (define 5))
      (expect-signals protocol-beta:invalid-field-definition (define ""))
      (expect-equal class (protocol-beta:find-message-type "pb_test.Second"))
      (define nil)
      (expect-equal nil (protocol-beta:find-message-type "pb_test.Second")))))

(deftest shipped-classes-stay
    (:suite well-known :claim "A schema that imports Google's uses the classes that come with the library, unless their package is given")
  (let* ((text "package pb_test.stay; import 'google/protobuf/timestamp.proto'; message M { optional google.protobuf.Timestamp at = 1; }")
         (class (first (load-text text)))
         (at (find-name "AT" "PB-TEST.STAY")))
    (expect-equal 'google.protobuf:timestamp
                  (type-of (slot-value (protocol-beta:decode-message class (octets 10 0)) at)))
    (expect-equal '(google.protobuf:timestamp)
                  (protocol-beta:load-schema "google/protobuf/timestamp.proto"))
    (load-text text :packages '(("google.protobuf" #:pb-test.google) ("pb_test.stay" #:pb-test.stay2)))
    (let ((copy (find-name "TIMESTAMP" "PB-TEST.GOOGLE")))
      (unwind-protect
           (progn
             (expect-equal copy (type-of (slot-value (protocol-beta:decode-message
                                                      (find-name "M" "PB-TEST.STAY2") (octets 10 0))
                                                     (find-name "AT" "PB-TEST.STAY2"))))
             ;; Its messages mean the same.
             (expect-equal '(3000000000 7)
                           (multiple-value-list
                            (protocol-beta:lisp-value (protocol-beta:wrap-value copy 3000000000 7)))))
        ;; The name goes back to the class of the library.
        (reinitialize-instance (find-class 'google.protobuf:timestamp)
                               :schema-name "google.protobuf.Timestamp")))))

;;; What they mean

(defun wrapped (class &rest arguments)
  "The octets of the message of the class called CLASS in GOOGLE.PROTOBUF that
WRAP-VALUE makes of ARGUMENTS."
  (encoded (apply #'protocol-beta:wrap-value (find-name class "GOOGLE.PROTOBUF") arguments)))

(defun unwrapped (class octets)
  "What the message of CLASS that OCTETS, a string in hexadecimal, encode means, as a
list of the values of LISP-VALUE, or the reason that it means nothing."
  (handler-case (multiple-value-list (protocol-beta:lisp-value
                                      (decoded (find-name class "GOOGLE.PROTOBUF") octets)))
    (protocol-beta:invalid-value (condition) (protocol-beta:invalid-value-reason condition))))

(deftest timestamps-are-universal-times
    (:suite well-known :claim "A Timestamp is a universal time and nanoseconds, from the year 1 to the year 9999")
  (expect-equal '() (wrapped "TIMESTAMP" (encode-universal-time 0 0 0 1 1 1970 0)))
  (expect-equal '(8 1 16 5) (wrapped "TIMESTAMP" (encode-universal-time 1 0 0 1 1 1970 0) 5))
  (expect-equal (list (encode-universal-time 1 0 0 1 1 1970 0) 5) (unwrapped "TIMESTAMP" "08 01 10 05"))
  (flet ((seconds (time)
           (google.protobuf:seconds (protocol-beta:wrap-value 'google.protobuf:timestamp time))))
    ;; The first and the last second, from Google's comments in timestamp.proto
    (let ((first (- 2208988800 62135596800)) (last (encode-universal-time 59 59 23 31 12 9999 0)))
      (expect-equal -62135596800 (seconds first))
      (expect-equal 253402300799 (seconds last))
      (dolist (arguments `((,(1- first)) (,(1+ last)) (0 -1) (0 1000000000) (1.5) (nil)))
        (expect-signals protocol-beta:invalid-value
            (apply #'protocol-beta:wrap-value 'google.protobuf:timestamp arguments)))))
  (expect-equal "a Timestamp has from 0 to 999,999,999 nanoseconds"
                (unwrapped "TIMESTAMP" "10 ff ff ff ff ff ff ff ff ff 01"))
  (expect-equal "a Timestamp is from the year 1 to the year 9999"
                (unwrapped "TIMESTAMP" "08 80 80 80 80 80 80 80 01")))

(deftest durations-are-seconds
    (:suite well-known :trials 300 :claim "A Duration is an exact number of seconds, up to 10,000 years either way")
  (with-factors ((seconds (signed 39)) (nanoseconds (unsigned 30)))
    (when (and (<= (abs seconds) 315576000000) (< nanoseconds 1000000000))
      (let* ((duration (+ seconds (/ (if (minusp seconds) (- nanoseconds) nanoseconds) 1000000000)))
             (message (protocol-beta:wrap-value 'google.protobuf:duration duration)))
        (expect-equal seconds (google.protobuf:seconds message))
        (expect-equal nanoseconds (abs (google.protobuf:nanos message)))
        (expect (eql duration (protocol-beta:lisp-value message)))))))

(deftest durations-have-limits
    (:suite well-known :claim "A number is rounded to nanoseconds, and one that is no Duration refused")
  (flet ((round-trip (value)
           (protocol-beta:lisp-value (protocol-beta:wrap-value 'google.protobuf:duration value))))
    (expect-equal -3/2 (round-trip -1.5))
    (expect-equal 333333333/1000000000 (round-trip 1/3))
    (expect-equal 1 (round-trip 9999999999/10000000000))
    (expect-equal 315576000000 (round-trip 315576000000))
    (dolist (value (list 315576000001 -315576000001 nil "1" :infinity #c(1 1)
                         (protocol-beta::bits-double #x7FF0000000000000)
                         (protocol-beta::bits-double #x7FF8000000000000)))
      (expect-signals protocol-beta:invalid-value (round-trip value))))
  (expect-equal "the seconds and nanoseconds of a Duration have the same sign"
                (unwrapped "DURATION" "08 01 10 ff ff ff ff ff ff ff ff ff 01"))
  (expect-equal "a Duration has at most 999,999,999 nanoseconds"
                (unwrapped "DURATION" "10 80 94 eb dc 03"))
  (expect-equal "a Duration has at most 315,576,000,000 seconds"
                (handler-case (protocol-beta:lisp-value (make-instance 'google.protobuf:duration
                                                                       :seconds 315576000001))
                  (protocol-beta:invalid-value (condition)
                    (protocol-beta:invalid-value-reason condition)))))

(defun random-lisp-value (prng depth)
  "A random value that a Value can hold, nested up to DEPTH times."
  (ecase (prng-below prng (if (plusp depth) 7 5))
    (0 :null)
    (1 t)
    (2 nil)
    (3 (random-scalar prng :double))
    (4 (random-scalar prng :string))
    (5 (coerce (loop repeat (prng-below prng 4) collect (random-lisp-value prng (1- depth))) 'vector))
    (6 (apply #'table (loop repeat (prng-below prng 4)
                            collect (random-scalar prng :string)
                            collect (random-lisp-value prng (1- depth)))))))

(deftest values-round-trip
    (:suite well-known :trials 300 :claim "Any value a Value can hold comes back from its encoding as it was")
  (with-factors ((value (make-generator (lambda (prng) (random-lisp-value prng 4)) "nested values")))
    (let ((message (protocol-beta:wrap-value 'google.protobuf:value value)))
      (expect (same-value-p value (protocol-beta:lisp-value message)))
      (expect (same-value-p value (protocol-beta:lisp-value
                                   (protocol-beta:decode-message
                                    'google.protobuf:value (protocol-beta:encode-message message))))))))

(deftest values-are-told-apart
    (:suite well-known :claim "Null, false, zero, the empty string, list and Struct stay apart, and what is no value is refused")
  (loop for (value . encoding) in `((:null 8 0) (nil 32 0) (t 32 1) (0 17 0 0 0 0 0 0 0 0)
                                    (:-zero 17 0 0 0 0 0 0 0 128) ("" 26 0) (#() 50 0)
                                    (,(table) 42 0) (#(nil) 50 4 10 2 32 0))
        do (expect-equal encoding (wrapped "VALUE" value)))
  (expect-equal "a Value has to hold something" (unwrapped "VALUE" ""))
  (expect-equal "a Value has to hold something" (unwrapped "LIST-VALUE" "0a 00"))
  (dolist (value (list '(1 2) 'other :other #\a #c(1 1) (expt 10 400) (table 1 2) (table "a" '(1))
                       (vector '(1))))
    (expect-signals protocol-beta:invalid-value (protocol-beta:wrap-value 'google.protobuf:value value)))
  (dolist (arguments '((google.protobuf:struct #()) (google.protobuf:list-value "ab") (google.protobuf:list-value "")
                       (google.protobuf:list-value (1))))
    (expect-signals protocol-beta:invalid-value (apply #'protocol-beta:wrap-value arguments))))

(deftest wrappers-hold-values
    (:suite well-known :claim "A wrapper is made of a value of its type and gives it back")
  (loop for (class value . encoding) in '(("BOOL-VALUE" t 8 1) ("BOOL-VALUE" nil)
                                          ("INT32-VALUE" -1 8 255 255 255 255 255 255 255 255 255 1)
                                          ("INT64-VALUE" 5 8 5) ("U-INT32-VALUE" 4294967295 8 255 255 255 255 15)
                                          ("U-INT64-VALUE" 0) ("STRING-VALUE" "a" 10 1 97)
                                          ("BYTES-VALUE" #(1 2) 10 2 1 2)
                                          ("FLOAT-VALUE" 1.0 13 0 0 128 63)
                                          ("DOUBLE-VALUE" 1d0 9 0 0 0 0 0 0 240 63))
        for name = (find-name class "GOOGLE.PROTOBUF")
        do (expect-equal encoding (wrapped class value) :description class)
           (expect (equalp value (protocol-beta:lisp-value (protocol-beta:wrap-value name value))) class))
  (loop for (class value) in '(("BOOL-VALUE" 1) ("INT32-VALUE" 2147483648) ("U-INT32-VALUE" -1)
                               ("STRING-VALUE" #(97)) ("BYTES-VALUE" "a") ("FLOAT-VALUE" "1"))
        do (expect-signals protocol-beta:invalid-value
               (protocol-beta:wrap-value (find-name class "GOOGLE.PROTOBUF") value))))

(deftest field-masks-are-paths
    (:suite well-known :claim "A FieldMask is the list of its paths")
  (expect-equal '(10 1 97 10 5 98 46 99 95 100) (wrapped "FIELD-MASK" '("a" "b.c_d")))
  (expect-equal '(("a" "b.c_d")) (unwrapped "FIELD-MASK" "0a 01 61 0a 05 62 2e 63 5f 64"))
  (expect-equal '(nil) (unwrapped "FIELD-MASK" ""))
  (dolist (value '("a" (1) #("a")))
    (expect-signals protocol-beta:invalid-value
        (protocol-beta:wrap-value 'google.protobuf:field-mask value))))

(deftest other-types-mean-nothing
    (:suite well-known :claim "LISP-VALUE and WRAP-VALUE refuse a message of another type")
  (expect-signals type-error (protocol-beta:lisp-value (make-instance 'sample)))
  (expect-signals type-error (protocol-beta:lisp-value (make-instance 'google.protobuf:empty)))
  (expect-signals type-error (protocol-beta:lisp-value 5))
  (expect-signals type-error (protocol-beta:wrap-value 'google.protobuf:empty nil))
  (expect-signals type-error (protocol-beta:wrap-value 'sample nil)))

;;; Any

(deftest any-holds-a-message
    (:suite well-known :claim "A message packed into an Any comes back from it, with the limits of decoding")
  (let ((any (protocol-beta:pack-any (protocol-beta:wrap-value 'google.protobuf:duration 5))))
    (expect-equal "type.googleapis.com/google.protobuf.Duration" (google.protobuf:type-url any))
    (expect-equal "google.protobuf.Duration" (protocol-beta:any-type-name any))
    (expect-equal 5 (protocol-beta:lisp-value (protocol-beta:unpack-any any)))
    (expect-equal "google.protobuf.Any" (protocol-beta:any-type-name (protocol-beta:pack-any any)))
    (expect-equal "a.example/x/google.protobuf.Any"
                  (google.protobuf:type-url (protocol-beta:pack-any any :url-prefix "a.example/x")))
    (expect-signals protocol-beta:limit-exceeded (protocol-beta:unpack-any any :max-size 1))
    (setf (google.protobuf:value any) (octets 8))
    (expect-signals protocol-beta:truncated-input (protocol-beta:unpack-any any)))
  (expect-signals protocol-beta:invalid-value (protocol-beta:pack-any (make-instance 'sample)))
  (dolist (function (list #'protocol-beta:any-type-name #'protocol-beta:unpack-any #'protocol-beta:pack-any))
    (expect-signals type-error (funcall function 5)))
  (expect-signals type-error (protocol-beta:unpack-any (make-instance 'sample))))

(deftest unknown-types-stay-packed
    (:suite well-known :claim "An Any of an unknown type is decoded and encoded as it is, and only unpacking it is an error")
  (loop for (url name) in '(("type.googleapis.com/pb_test.Nowhere" "pb_test.Nowhere") ("a/b/c" "c")
                            ("/x" "x") ("pb_test.Nowhere" nil) ("a/" nil) ("" nil))
        do (let* ((octets (protocol-beta:encode-message
                           (make-instance 'google.protobuf:any :type-url url :value (octets 1 2 3))))
                  (any (protocol-beta:decode-message 'google.protobuf:any octets)))
             (expect-equal name (protocol-beta:any-type-name any) :description url)
             (expect (equalp octets (protocol-beta:encode-message any)))
             (expect-equal (list name (format nil "There is no message class for the type ~S." name))
                           (handler-case (protocol-beta:unpack-any any)
                             (protocol-beta:unknown-type (condition)
                               (list (protocol-beta:unknown-type-name condition)
                                     (princ-to-string condition))))))))

(defclass open-to-names (protocol-beta:message) ()
  (:metaclass protocol-beta:message-class)
  (:documentation "A message to give an extension with names."))

(deftest schema-names-are-checked
    (:suite well-known :claim "A name for the schema or for JSON has to be a string, and an enum's name one of its keywords")
  (flet ((reason (function)
           (handler-case (progn (funcall function) nil)
             (protocol-beta:invalid-field-definition (condition)
               (protocol-beta::invalid-field-definition-reason condition)))))
    (loop for (options expected) in '(((:schema-name 5) "5 is not a name in a schema")
                                      ((:schema-name "") "\"\" is not a name in a schema")
                                      ((:json-name nil) "NIL is not a name in JSON")
                                      ((:json-name "") nil))
          do (expect-equal expected
                           (reason (lambda ()
                                     (apply #'protocol-beta:ensure-extension 'named-extension 'open-to-names
                                            :number 1900 :field-type :int32 options)))))
    (loop for (options expected) in '(((:schema-name 5) "5 is not a name in a schema")
                                      ((:names ((:a "A")))
                                       "(:A \"A\") is not a list of a name in the schema and one of its keywords")
                                      ((:names (("" :a)))
                                       "(\"\" :A) is not a list of a name in the schema and one of its keywords")
                                      ((:names (("B" :b)))
                                       "(\"B\" :B) is not a list of a name in the schema and one of its keywords")
                                      ((:json-names (("" :b)))
                                       "(\"\" :B) is not a list of a name in JSON and one of its keywords")
                                      ((:json-names ((5 :a)))
                                       "(5 :A) is not a list of a name in JSON and one of its keywords")
                                      ((:json-names (("" :a))) nil))
          do (expect-equal expected
                           (reason (lambda ()
                                     (apply #'protocol-beta:ensure-enum 'named-enum '((:a 0)) options)))))))
