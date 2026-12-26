;;;; t/wire.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.
(in-package #:protocol-beta-test)

(deftest varint-known-answers
    (:suite wire :claim "Varints are written as the encoding guide's examples and edge values")
  (loop for (value . octets) in '((0 0) (1 1) (127 #x7F) (128 #x80 #x01)
                                  (150 #x96 #x01) (300 #xAC #x02)
                                  (#.(1- (ash 1 64)) #xFF #xFF #xFF #xFF #xFF #xFF #xFF #xFF #xFF #x01))
        do (expect-equal octets (coerce (written #'protocol-beta::write-varint value) 'list))
           (expect-equal value (read-back #'protocol-beta::read-varint (apply #'octets octets)))))

(deftest varints-round-trip
    (:suite wire :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "Every 64-bit integer reads back from its varint, in the size computed for it")
  (with-factors ((value (unsigned 64)))
    (let ((octets (written #'protocol-beta::write-varint value)))
      (expect-equal value (read-back #'protocol-beta::read-varint octets))
      (expect-equal (length octets) (protocol-beta::varint-size value)))))

(deftest overlong-varints
    (:suite wire :claim "A varint padded with zeros up to ten octets is read, as Google's parsers do")
  (expect-equal 1 (read-back #'protocol-beta::read-varint (octets #x81 #x00)))
  (expect-equal 1 (read-back #'protocol-beta::read-varint
                             (octets #x81 #x80 #x80 #x80 #x80 #x80 #x80 #x80 #x80 #x00))))

(deftest bad-varints
    (:suite wire :claim "A truncated varint, an 11th octet and a 65th bit are each refused")
  (expect-signals protocol-beta:truncated-input
      (read-back #'protocol-beta::read-varint (octets)))
  (loop for size from 1 to 9
        do (expect-signals protocol-beta:truncated-input
               (read-back #'protocol-beta::read-varint
                          (make-array size :element-type '(unsigned-byte 8) :initial-element #x80))))
  (expect-signals protocol-beta:invalid-varint
      (read-back #'protocol-beta::read-varint
                 (octets #xFF #xFF #xFF #xFF #xFF #xFF #xFF #xFF #xFF #x02)))
  (expect-signals protocol-beta:invalid-varint
      (read-back #'protocol-beta::read-varint
                 (make-array 20 :element-type '(unsigned-byte 8) :initial-element #x80))))

(deftest signed-integers-round-trip
    (:suite wire :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "Signed integers come back from two's complement and from zigzag form")
  (with-factors ((value (signed 64)))
    (expect-equal value (protocol-beta::signed-64 (protocol-beta::unsigned-64 value)))
    (expect-equal value (protocol-beta::zigzag-decode (protocol-beta::zigzag-encode value)))
    (expect (typep (protocol-beta::zigzag-encode value) '(unsigned-byte 64)))))

(deftest signed-integers-at-the-edges
    (:suite wire :claim "Bit 63 alone makes a 64-bit integer negative")
  (loop for (unsigned signed) in '((#x7FFFFFFFFFFFFFFF #x7FFFFFFFFFFFFFFF) (#x4000000000000000 #x4000000000000000)
                                   (#x8000000000000000 #x-8000000000000000) (#xFFFFFFFFFFFFFFFF -1))
        do (expect-equal signed (protocol-beta::signed-64 unsigned))
           (expect-equal unsigned (protocol-beta::unsigned-64 signed))))

(deftest zigzag-known-answers
    (:suite wire :claim "Zigzag maps the values in the encoding guide's table")
  (loop for (value zigzag) in '((0 0) (-1 1) (1 2) (-2 3) (#x7FFFFFFF #xFFFFFFFE) (#x-80000000 #xFFFFFFFF))
        do (expect-equal zigzag (protocol-beta::zigzag-encode value))
           (expect-equal value (protocol-beta::zigzag-decode zigzag))))

(deftest fixed-widths
    (:suite wire :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "Fixed-width integers are little-endian and read back")
  (with-factors ((value (unsigned 64)))
    (let ((octets (written #'protocol-beta::write-fixed value 8)))
      (expect-equal (ldb (byte 8 0) value) (aref octets 0))
      (expect-equal (ldb (byte 8 56) value) (aref octets 7))
      (expect-equal value (read-back #'protocol-beta::read-fixed octets 8)))
    (let ((low (ldb (byte 32 0) value)))
      (expect-equal low (read-back #'protocol-beta::read-fixed
                                   (written #'protocol-beta::write-fixed low 4) 4)))))

(deftest tags
    (:suite wire :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "A tag gives back its field number and wire type")
  (with-factors ((number (integers 1 (1- (ash 1 29)))) (type (integers 0 5)))
    (expect-values (list number type)
                   (read-back #'protocol-beta::read-tag
                              (written #'protocol-beta::write-tag number type)))))

(deftest bad-tags
    (:suite wire :claim "Field number 0, a number above 2^29-1, wire types 6 and 7 and more than five octets are refused, where the tag starts")
  (dolist (tag (list 0 5 (ash 1 32) (logior 8 6) (logior 8 7)))
    (expect-signals protocol-beta:invalid-tag
        (read-back #'protocol-beta::read-tag (written #'protocol-beta::write-varint tag))))
  (expect-equal 0 (handler-case (read-back #'protocol-beta::read-tag (octets #x0E))
                    (protocol-beta:invalid-tag (condition)
                      (protocol-beta:decode-error-position condition))))
  (expect-values '(1 0) (read-back #'protocol-beta::read-tag (octets #x88 #x80 #x80 #x80 0)))
  (expect-signals protocol-beta:invalid-tag
      (read-back #'protocol-beta::read-tag (octets #x88 #x80 #x80 #x80 #x80 0))))

(deftest lengths-are-checked-first
    (:suite wire :claim "A length beyond the input is refused before anything of that size is allocated")
  (dolist (length (list 1 1000 (ash 1 31) (1- (ash 1 64))))
    (expect-signals protocol-beta:truncated-input
        (read-back #'protocol-beta::read-length (written #'protocol-beta::write-varint length)))
    (expect-signals protocol-beta:truncated-input
        (read-back #'protocol-beta::read-octets (octets) length))
    (expect-signals protocol-beta:truncated-input
        (read-back #'protocol-beta::read-string (octets) length))
    (expect-signals protocol-beta:truncated-input
        (read-back #'protocol-beta::call-within (octets) length #'identity)))
  (loop for size below 8
        do (expect-signals protocol-beta:truncated-input
               (read-back #'protocol-beta::read-fixed
                          (make-array size :element-type '(unsigned-byte 8)) 8))))

(deftest lengths-that-fit
    (:suite wire :claim "A length, octets and text within the input are read, and the reader moves past them")
  (let ((reader (protocol-beta::make-octet-reader (octets 3 #x61 #xC3 #xA9 1 2 #xFF))))
    (expect-equal 3 (protocol-beta::read-length reader))
    (expect-equal (coerce (list #\a (code-char #xE9)) 'string)
                  (protocol-beta::read-string reader 3))
    (expect (equalp #(1 2) (protocol-beta::read-octets reader 2)))
    (expect-equal nil (protocol-beta::read-string reader 1))
    (expect-equal 255 (protocol-beta::read-fixed reader 1))
    (expect (protocol-beta::reader-done-p reader))))

(deftest size-limit
    (:suite wire :claim "Input over the size limit is refused, and input at the limit is not")
  (let ((input (make-array 10 :element-type '(unsigned-byte 8))))
    (expect-no-signal (protocol-beta::make-octet-reader input :max-size 10))
    (expect-no-signal (protocol-beta::make-octet-reader input :max-size nil))
    (expect-no-signal (protocol-beta::make-octet-reader input :start 1 :max-size 9))
    (expect-signals protocol-beta:limit-exceeded
        (protocol-beta::make-octet-reader input :max-size 9))
    (handler-case (protocol-beta::make-octet-reader input :max-size 9)
      (protocol-beta:limit-exceeded (condition)
        (expect-equal :size (protocol-beta:limit-exceeded-kind condition))
        (expect-equal 9 (protocol-beta:limit-exceeded-limit condition))))
    (expect-signals type-error (protocol-beta::make-octet-reader input :start 11))
    (expect-signals type-error (protocol-beta::make-octet-reader input :end 11))
    (expect-signals type-error (protocol-beta::make-octet-reader input :start -1))
    (expect-signals type-error (protocol-beta::make-octet-reader input :start 1 :end :last))
    (expect-signals type-error (protocol-beta::make-octet-reader input :start 5 :end 4))
    (expect-signals type-error (protocol-beta::make-octet-reader input :max-size -1))))

(deftest input-vectors
    (:suite wire :claim "Any vector of octets is accepted, and anything else is a type error")
  (expect-equal 150 (read-back #'protocol-beta::read-varint (vector #x96 #x01)))
  (expect-equal 150 (read-back #'protocol-beta::read-varint
                               (make-array 2 :adjustable t :fill-pointer t
                                             :initial-contents '(#x96 #x01))))
  (expect-signals type-error (read-back #'protocol-beta::read-varint (vector 256)))
  (expect-signals type-error (read-back #'protocol-beta::read-varint (vector :a)))
  (expect-signals type-error (read-back #'protocol-beta::read-varint '(1 2))))

(defun nested-groups (depth)
  "DEPTH groups of field 1, one inside the other, without the first start tag."
  (concatenate '(simple-array (unsigned-byte 8) (*))
               (make-array (1- depth) :initial-element #x0B)
               (make-array depth :initial-element #x0C)))

(deftest depth-limit
    (:suite wire :claim "Groups nest as deeply as the limit allows and no deeper")
  (flet ((skip (depth limit)
           (let ((reader (protocol-beta::make-octet-reader (nested-groups depth) :max-depth limit)))
             (protocol-beta::skip-value reader 1 3)
             (protocol-beta::reader-done-p reader))))
    (expect (skip 100 100))
    (expect (skip 5 5))
    (expect-signals protocol-beta:limit-exceeded (skip 6 5))
    (expect-signals protocol-beta:limit-exceeded (skip 100000 100))
    (expect-signals protocol-beta:limit-exceeded (skip 1 0)))
  (expect-signals protocol-beta:limit-exceeded
      (protocol-beta::call-within (protocol-beta::make-octet-reader (octets 0) :max-depth 0)
                                  1 #'identity)))

(deftest siblings-share-a-depth
    (:suite wire :claim "Any number of messages and groups side by side count as one level")
  (let ((reader (protocol-beta::make-octet-reader (octets #x0C #x0C #x0C 7 7) :max-depth 1)))
    (dotimes (count 3)
      (protocol-beta::skip-value reader 1 3))
    (dotimes (count 2)
      (protocol-beta::call-within reader 1 #'protocol-beta::read-varint))
    (expect (protocol-beta::reader-done-p reader))))

(deftest within-a-message
    (:suite wire :claim "A nested read can't pass its own end, and afterwards the outer end is back")
  (let ((reader (protocol-beta::make-octet-reader (octets #x80 #x01 #x05))))
    (expect-signals protocol-beta:truncated-input
        (protocol-beta::call-within reader 1 #'protocol-beta::read-varint)))
  (let ((reader (protocol-beta::make-octet-reader (octets #x05))))
    (expect-signals protocol-beta:truncated-input
        (protocol-beta::call-within reader 0 #'protocol-beta::read-varint)))
  (let ((reader (protocol-beta::make-octet-reader (octets #x80 #x01 #x05))))
    (expect-equal 128 (protocol-beta::call-within reader 2 #'protocol-beta::read-varint))
    (expect-equal 5 (protocol-beta::read-varint reader))
    (expect (protocol-beta::reader-done-p reader))))

(deftest skipping
    (:suite wire :claim "Every kind of value is skipped to exactly its end")
  (loop for (type . octets) in '((0 #x96 #x01) (1 1 2 3 4 5 6 7 8) (2 3 1 2 3) (5 1 2 3 4)
                                 (3 #x10 #x01 #x1B #x1C #x0C))
        do (let ((reader (protocol-beta::make-octet-reader (apply #'octets octets))))
             (protocol-beta::skip-value reader 1 type)
             (expect (protocol-beta::reader-done-p reader)))
           (expect-signals protocol-beta:truncated-input
               (protocol-beta::skip-value
                (protocol-beta::make-octet-reader (apply #'octets (butlast octets))) 1 type)))
  (expect-signals protocol-beta:invalid-tag
      (read-back #'protocol-beta::skip-value (octets) 1 4))
  (expect-signals protocol-beta:invalid-tag
      (read-back #'protocol-beta::skip-value (octets #x14) 1 3)))

(deftest writer-grows
    (:suite wire :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "What is written backwards in pieces comes out whole, however long")
  (with-factors ((first (octet-vectors 600)) (second (octet-vectors 600)))
    (let ((writer (protocol-beta::make-octet-writer)))
      (protocol-beta::write-octets writer second)
      (protocol-beta::write-octets writer first)
      (expect-equal (+ (length first) (length second)) (protocol-beta::writer-size writer))
      (expect (equalp (concatenate 'vector first second)
                      (protocol-beta::writer-result writer))))))

(deftest writer-limits
    (:suite wire :claim "A writer refuses to pass its size and depth limits")
  (let ((writer (protocol-beta::make-octet-writer :max-size 3)))
    (protocol-beta::write-octets writer (octets 1 2 3))
    (expect-signals protocol-beta:encode-error (protocol-beta::write-varint writer 1)))
  (labels ((nest (writer) (protocol-beta::call-measured writer #'nest)))
    (expect-signals protocol-beta:encode-error (nest (protocol-beta::make-octet-writer)))))

(deftest measured-writing
    (:suite wire :claim "A nested value is preceded by its length")
  (expect-equal '(3 1 2 3)
                (coerce (written #'protocol-beta::call-measured
                                 (lambda (writer) (protocol-beta::write-octets writer (octets 1 2 3))))
                        'list))
  (expect-equal '(2 5 6 9)
                (coerce (written (lambda (writer)
                                   (protocol-beta::write-varint writer 9)
                                   (protocol-beta::call-measured
                                    writer (lambda (writer)
                                             (protocol-beta::write-octets writer (octets 5 6))))))
                        'list)))

(deftest hostile-octets
    (:suite wire :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "Random octets are either skipped field by field or refused with a DECODE-ERROR")
  (with-factors ((input (octet-vectors 60)))
    (expect (handler-case
                (let ((reader (protocol-beta::make-octet-reader input)))
                  (loop until (protocol-beta::reader-done-p reader)
                        do (multiple-value-call #'protocol-beta::skip-value reader
                             (protocol-beta::read-tag reader)))
                  t)
              (protocol-beta:decode-error () t)))))

(deftest conditions-explain-themselves
    (:suite wire :claim "Every condition prints as a sentence with its position, path and limit")
  (flet ((report (condition) (princ-to-string condition)))
    (loop for (type text) in '((protocol-beta:decode-error "Invalid input at octet 7 in field a.b.")
                               (protocol-beta:truncated-input "The input ends inside a value at octet 7 in field a.b.")
                               (protocol-beta:invalid-varint "A variable-length integer has more than 64 bits at octet 7 in field a.b.")
                               (protocol-beta:invalid-tag "Invalid field tag at octet 7 in field a.b.")
                               (protocol-beta:invalid-utf-8 "A string is not valid UTF-8 at octet 7 in field a.b.")
                               (protocol-beta:unsupported-character "This Lisp has no characters above U+FFFF, and there is one at octet 7 in field a.b."))
          do (expect-equal text (report (make-condition type :position 7 :path '(a b)))))
    (expect-equal "The input exceeds the depth limit of 100 at octet 0."
                  (report (make-condition 'protocol-beta:limit-exceeded
                                          :kind :depth :limit 100 :position 0)))
    (expect-equal "Can't encode 5 in field a: too big."
                  (report (make-condition 'protocol-beta:encode-error
                                          :value 5 :path '(a) :reason "too big")))
    (loop with *package* = (find-package '#:protocol-beta-test)
          for (text class-name slot-name)
            in '(("The definition of FOO, field BAR: it is odd." foo bar)
                 ("The definition of FOO: it is odd." foo nil)
                 ("The field BAR: it is odd." nil bar))
          do (expect-equal text (report (make-condition 'protocol-beta:invalid-field-definition
                                                        :class-name class-name :slot-name slot-name
                                                        :reason "it is odd")))))
  (expect (search "2 of 3" (let ((reader (protocol-beta::make-octet-reader (octets 1 1 1))))
                             (protocol-beta::read-varint reader)
                             (protocol-beta::read-varint reader)
                             (prin1-to-string reader))))
  (expect (search "0 octets" (prin1-to-string (protocol-beta::make-octet-writer)))))
