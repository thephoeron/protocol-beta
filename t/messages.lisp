;;;; t/messages.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta-test)

;;; Encoding and decoding, with classes written as plain DEFCLASS forms.  The
;;; octets in these tests come from Protocol Buffers' encoding guide or were
;;; worked out by hand from it, not from this library.

(defsuite messages :parent all
  :documentation "Messages to octets and back.")

(eval-when (:compile-toplevel :load-toplevel :execute)
  (protocol-beta:ensure-enum 'shade '((:none 0) (:light 1) (:dark 2) (:black 2) (:negative -1))
                             :documentation "An open enum with an alias.")
  (protocol-beta:ensure-enum 'size '((:small 1) (:large 2)) :closed t))

(defclass sample (protocol-beta:message)
  ((int32 :accessor int32 :initarg :int32 :number 1 :field-type :int32)
   (text :accessor text :initarg :text :number 2 :field-type :string)
   (inner :accessor inner :initarg :inner :number 3 :field-type sample)
   (uint32 :accessor uint32 :initarg :uint32 :number 4 :field-type :uint32)
   (int64 :accessor int64 :initarg :int64 :number 5 :field-type :int64)
   (uint64 :accessor uint64 :initarg :uint64 :number 6 :field-type :uint64)
   (sint32 :accessor sint32 :initarg :sint32 :number 7 :field-type :sint32)
   (sint64 :accessor sint64 :initarg :sint64 :number 8 :field-type :sint64)
   (fixed32 :accessor fixed32 :initarg :fixed32 :number 9 :field-type :fixed32)
   (fixed64 :accessor fixed64 :initarg :fixed64 :number 10 :field-type :fixed64)
   (sfixed32 :accessor sfixed32 :initarg :sfixed32 :number 11 :field-type :sfixed32)
   (sfixed64 :accessor sfixed64 :initarg :sfixed64 :number 12 :field-type :sfixed64)
   (single :accessor single :initarg :single :number 13 :field-type :float)
   (twice :accessor twice :initarg :twice :number 14 :field-type :double)
   (flag :accessor flag :initarg :flag :number 15 :field-type :bool)
   (raw :accessor raw :initarg :raw :number 16 :field-type :bytes)
   (shade :accessor shade :initarg :shade :number 17 :field-type shade)
   (size :accessor size :initarg :size :number 18 :field-type size)
   (loose :accessor loose :initarg :loose :number 19 :field-type :string :verify-utf-8 nil))
  (:metaclass protocol-beta:message-class)
  (:documentation "A field of every type, each holding one value."))

(defclass many (protocol-beta:message)
  ((numbers :accessor numbers :initarg :numbers :number 1 :field-type :int32 :label :repeated)
   (loose-numbers :accessor loose-numbers :initarg :loose-numbers
                  :number 2 :field-type :int32 :label :repeated :packed nil)
   (texts :accessor texts :initarg :texts :number 3 :field-type :string :label :repeated)
   (samples :accessor samples :initarg :samples :number 4 :field-type sample :label :repeated)
   (sizes :accessor sizes :initarg :sizes :number 5 :field-type size :label :repeated)
   (loose-sizes :accessor loose-sizes :initarg :loose-sizes
                :number 6 :field-type size :label :repeated :packed nil)
   (halves :accessor halves :initarg :halves :number 7 :field-type :fixed32 :label :repeated))
  (:metaclass protocol-beta:message-class)
  (:documentation "Repeated fields."))

(defclass maps (protocol-beta:message)
  ((by-number :accessor by-number :initarg :by-number :number 1 :field-type (:map :sint32 :string))
   (by-text :accessor by-text :initarg :by-text :number 2 :field-type (:map :string sample))
   (by-flag :accessor by-flag :initarg :by-flag :number 3 :field-type (:map :bool shade))
   (by-size :accessor by-size :initarg :by-size :number 4 :field-type (:map :int32 size))
   (loosely :accessor loosely :initarg :loosely :number 5 :field-type (:map :string :string)
            :verify-utf-8 nil))
  (:metaclass protocol-beta:message-class)
  (:documentation "Maps."))

(defclass strict (protocol-beta:message)
  ((needed :accessor needed :initarg :needed :number 1 :field-type :int32 :label :required)
   (also :accessor also :initarg :also :number 2 :field-type :int32 :label :required)
   (below :accessor below :initarg :below :number 3 :field-type strict)
   (each :accessor each-of :initarg :each :number 4 :field-type strict :label :repeated)
   (mapped :accessor mapped :initarg :mapped :number 5 :field-type (:map :int32 strict)))
  (:metaclass protocol-beta:message-class)
  (:documentation "Required fields, at every place a message can be."))

(defclass implicit (protocol-beta:message)
  ((number :accessor implicit-number :initarg :number :number 1 :field-type :int32
           :presence :implicit)
   (text :accessor text :initarg :text :number 2 :field-type :string :presence :implicit)
   (raw :accessor raw :initarg :raw :number 3 :field-type :bytes :presence :implicit)
   (flag :accessor flag :initarg :flag :number 4 :field-type :bool :presence :implicit)
   (twice :accessor twice :initarg :twice :number 5 :field-type :double :presence :implicit)
   (shade :accessor shade :initarg :shade :number 6 :field-type shade :presence :implicit)
   (inner :accessor inner :initarg :inner :number 7 :field-type implicit :presence :implicit))
  (:metaclass protocol-beta:message-class)
  (:documentation "Fields without presence, as in proto3."))

(defclass either (protocol-beta:message)
  ((first :accessor either-first :initarg :first :number 1 :field-type :int32 :oneof choice)
   (second :accessor either-second :initarg :second :number 2 :field-type sample :oneof choice)
   (third :accessor either-third :initarg :third :number 3 :field-type size :oneof choice)
   (apart :accessor apart :initarg :apart :number 4 :field-type :int32))
  (:metaclass protocol-beta:message-class)
  (:documentation "A oneof with a number, a message and a closed enum."))

(defclass grouped (protocol-beta:message)
  ((one :accessor one :initarg :one :number 1 :field-type sample :delimited t)
   (several :accessor several :initarg :several :number 2 :field-type sample :delimited t
            :label :repeated))
  (:metaclass protocol-beta:message-class)
  (:documentation "Groups."))

;;; Helpers

(defun hex (text)
  "The octets that TEXT, pairs of hexadecimal digits with spaces between, stands for."
  (coerce (loop for part in (uiop:split-string text)
                unless (string= part "") collect (parse-integer part :radix 16))
          '(simple-array (unsigned-byte 8) (*))))

(defun encoded (message &rest options)
  "MESSAGE encoded with OPTIONS, as a list."
  (coerce (apply #'protocol-beta:encode-message message options) 'list))

(defun decoded (class text &rest options)
  "The message of CLASS that TEXT, hexadecimal, encodes, decoded with OPTIONS."
  (apply #'protocol-beta:decode-message class (hex text) options))

(defun decoding-problem (class text &rest options)
  "The type, position and path of the DECODE-ERROR that DECODED signals, or NIL."
  (handler-case (progn (apply #'decoded class text options) nil)
    (protocol-beta:decode-error (condition)
      (list (type-of condition) (protocol-beta:decode-error-position condition)
            (protocol-beta:decode-error-path condition)))))

(defun encoding-problem (message &rest options)
  "The path of the ENCODE-ERROR that encoding MESSAGE signals, or :NONE."
  (handler-case (progn (apply #'encoded message options) :none)
    (protocol-beta:encode-error (condition)
      (princ-to-string condition)
      (protocol-beta:encode-error-path condition))))

(defun table (&rest plist)
  "A hash table with the keys and values of PLIST."
  (let ((table (make-hash-table :test 'equal)))
    (loop for (key value) on plist by #'cddr
          do (setf (gethash key table) value))
    table))

(defun same-value-p (first second)
  "True if FIRST and SECOND, values of fields, are the same."
  (cond ((and (typep first 'protocol-beta:message) (typep second 'protocol-beta:message))
         (same-message-p first second))
        ((and (hash-table-p first) (hash-table-p second))
         (and (= (hash-table-count first) (hash-table-count second))
              (loop for key being the hash-keys of first using (hash-value value)
                    always (multiple-value-bind (other found-p) (gethash key second)
                             (and found-p (same-value-p value other))))))
        ((and (stringp first) (stringp second)) (string= first second))
        ((and (typep first 'sequence) (typep second 'sequence))
         (and (= (length first) (length second)) (every #'same-value-p first second)))
        ((and (floatp first) (floatp second))
         ;; Bits tell negative zero and NaN.
         (eql (protocol-beta::double-bits first) (protocol-beta::double-bits second)))
        (t (eql first second))))

(defun same-message-p (first second)
  "True if FIRST and SECOND have the same class, the same fields set to the same
values, and the same unknown fields."
  (and (eq (class-of first) (class-of second))
       (equalp (protocol-beta:unknown-fields first) (protocol-beta:unknown-fields second))
       (loop for field across (protocol-beta::layout-fields
                               (protocol-beta::class-layout (class-of first)))
             for set-p = (protocol-beta::set-p first field)
             always (and (eq (and set-p t) (and (protocol-beta::set-p second field) t))
                         (or (not set-p)
                             (same-value-p (protocol-beta::field-value first field)
                                           (protocol-beta::field-value second field)))))))

;;; Known answers

(deftest known-encodings
    (:suite messages :claim "Every type of field encodes as the encoding guide says, and decodes back")
  (loop for (message text)
          in (list (list (make-instance 'sample :int32 150) "08 96 01")
                   (list (make-instance 'sample :text "testing") "12 07 74 65 73 74 69 6e 67")
                   (list (make-instance 'sample :inner (make-instance 'sample :int32 150)) "1a 03 08 96 01")
                   (list (make-instance 'sample :int32 -2) "08 fe ff ff ff ff ff ff ff ff 01")
                   (list (make-instance 'sample :uint32 4294967295) "20 ff ff ff ff 0f")
                   (list (make-instance 'sample :int64 -1) "28 ff ff ff ff ff ff ff ff ff 01")
                   (list (make-instance 'sample :uint64 18446744073709551615)
                         "30 ff ff ff ff ff ff ff ff ff 01")
                   (list (make-instance 'sample :sint32 -2147483648) "38 ff ff ff ff 0f")
                   (list (make-instance 'sample :sint64 1) "40 02")
                   (list (make-instance 'sample :fixed32 1) "4d 01 00 00 00")
                   (list (make-instance 'sample :fixed64 258) "51 02 01 00 00 00 00 00 00")
                   (list (make-instance 'sample :sfixed32 -1) "5d ff ff ff ff")
                   (list (make-instance 'sample :sfixed64 -2) "61 fe ff ff ff ff ff ff ff")
                   (list (make-instance 'sample :single 1.5) "6d 00 00 c0 3f")
                   (list (make-instance 'sample :twice -2d0) "71 00 00 00 00 00 00 00 c0")
                   (list (make-instance 'sample :flag t) "78 01")
                   (list (make-instance 'sample :raw (octets 0 255)) "82 01 02 00 ff")
                   (list (make-instance 'sample :shade :negative) "88 01 ff ff ff ff ff ff ff ff ff 01")
                   (list (make-instance 'sample :size :large) "90 01 02")
                   (list (make-instance 'many :numbers '(3 270 86942)) "0a 06 03 8e 02 9e a7 05")
                   (list (make-instance 'many :loose-numbers '(1 2)) "10 01 10 02")
                   (list (make-instance 'many :texts '("a" "")) "1a 01 61 1a 00")
                   (list (make-instance 'many :samples (list (make-instance 'sample)
                                                             (make-instance 'sample :flag nil)))
                         "22 00 22 02 78 00")
                   (list (make-instance 'many :halves '(1 2)) "3a 08 01 00 00 00 02 00 00 00")
                   (list (make-instance 'maps :by-number (table 1 "b" -1 "a"))
                         "0a 05 08 01 12 01 61 0a 05 08 02 12 01 62")
                   (list (make-instance 'grouped :one (make-instance 'sample :int32 1)) "0b 08 01 0c")
                   (list (make-instance 'grouped :several (list (make-instance 'sample)
                                                                (make-instance 'sample :flag t)))
                         "13 14 13 78 01 14"))
        do (expect-equal (coerce (hex text) 'list) (encoded message) :description text)
           (expect (same-message-p message (decoded (class-name (class-of message)) text)))))

(deftest fields-are-written-in-order
    (:suite messages :claim "Fields are written by number, whatever order they were set in, and unknown ones last")
  (let ((message (decoded 'sample "f8 01 07 20 02 08 01")))
    (expect-equal (coerce (hex "08 01 20 02 f8 01 07") 'list) (encoded message))
    (setf (text message) "x")
    (expect-equal (coerce (hex "08 01 12 01 78 20 02 f8 01 07") 'list) (encoded message))))

(deftest numbers-are-cut-to-their-type
    (:suite messages :claim "A varint with more bits than the field has loses the upper ones, and any but 0 is true")
  (expect-equal 1 (int32 (decoded 'sample "08 81 80 80 80 10")))
  (expect-equal -1 (int32 (decoded 'sample "08 ff ff ff ff 0f")))
  (expect-equal 1 (uint32 (decoded 'sample "20 81 80 80 80 10")))
  (expect-equal 0 (sint32 (decoded 'sample "38 80 80 80 80 10")))
  (expect-equal t (flag (decoded 'sample "78 80 02")))
  (expect-equal :light (shade (decoded 'sample "88 01 81 80 80 80 10"))))

(deftest last-value-wins
    (:suite messages :claim "Of several values for a field that holds one, the last counts, but messages merge")
  (expect-equal 2 (int32 (decoded 'sample "08 01 08 02")))
  (let ((message (decoded 'sample "1a 04 08 01 20 01 1a 02 08 02")))
    (expect-equal '(2 1) (list (int32 (inner message)) (uint32 (inner message)))))
  (let ((message (decoded 'grouped "0b 08 01 20 01 0c 0b 08 02 0c")))
    (expect-equal '(2 1) (list (int32 (one message)) (uint32 (one message))))))

;;; Presence

(deftest explicit-zero-is-written
    (:suite messages :claim "A field with explicit presence is written when set to zero, false or empty, and one without isn't")
  (expect-equal (coerce (hex "08 00 12 00 78 00") 'list)
                (encoded (make-instance 'sample :int32 0 :text "" :flag nil)))
  (let ((message (make-instance 'implicit :number 0 :text "" :raw (octets) :flag nil :twice 0d0
                                          :shade :none :inner nil)))
    (expect-equal '() (encoded message))
    (dolist (name '(number text raw flag twice shade inner))
      (expect (not (protocol-beta:field-set-p message name)))))
  (expect-equal (coerce (hex "08 01 12 01 61 1a 01 00 20 01 29 00 00 00 00 00 00 00 80 30 01 3a 00") 'list)
                (encoded (make-instance 'implicit :number 1 :text "a" :raw (octets 0) :flag t
                                                  :twice (protocol-beta::bits-double (ash 1 63))
                                                  :shade :light :inner (make-instance 'implicit))))
  ;; NaNs, quiet and not: some Lisps signal an error when one is compared.  A
  ;; number too small for a double is zero there.
  (dolist (text '("29 01 00 00 00 00 00 f0 7f" "29 00 00 00 00 00 00 f8 ff"))
    (expect-equal 9 (length (encoded (decoded 'implicit text))) :description text))
  (expect-equal '() (encoded (make-instance 'implicit :twice (expt 10 -400))))
  (expect-signals protocol-beta:encode-error (encoded (make-instance 'implicit :twice "0"))))

(deftest fields-are-set-and-cleared
    (:suite messages :claim "FIELD-SET-P says whether a field would be written, and CLEAR-FIELD unsets it")
  (let ((message (make-instance 'sample :int32 0 :inner nil)))
    (expect (protocol-beta:field-set-p message 'int32))
    (expect (not (protocol-beta:field-set-p message 'inner)))
    (expect (not (protocol-beta:field-set-p message 'text)))
    (expect (eq message (protocol-beta:clear-field message 'int32)))
    (expect (not (protocol-beta:field-set-p message 'int32)))
    (expect-equal '() (encoded message))
    (expect-signals type-error (protocol-beta:field-set-p message 'no-such-field))
    (expect-signals type-error (protocol-beta:clear-field message 'no-such-field))
    (expect-signals type-error (protocol-beta:field-set-p 5 'int32))))

(deftest repeated-fields-grow
    (:suite messages :claim "An unset repeated field or map reads as one that can be filled, and counts as set once it is")
  (let ((message (make-instance 'many)))
    (expect-equal 0 (length (numbers message)))
    (expect (not (protocol-beta:field-set-p message 'numbers)))
    (vector-push-extend 7 (numbers message))
    (expect (protocol-beta:field-set-p message 'numbers))
    (expect-equal '(10 1 7) (encoded message)))
  (let ((message (make-instance 'maps)))
    (expect-equal 0 (hash-table-count (by-text message)))
    (expect (not (protocol-beta:field-set-p message 'by-text)))
    (setf (gethash "k" (by-text message)) (make-instance 'sample))
    (expect (protocol-beta:field-set-p message 'by-text))
    (expect-equal (coerce (hex "12 05 0a 01 6b 12 00") 'list) (encoded message))))

(deftest default-of-an-enum
    (:suite messages :claim "An unset enum field reads as the enum's first value, and a message field as NIL")
  (let ((message (make-instance 'sample)))
    (expect-equal '(:none :small nil) (list (shade message) (size message) (inner message)))))

(deftest required-fields
    (:suite messages :claim "A missing required field is an error at any depth, once everything has been read, unless the caller says not")
  (expect-equal '(protocol-beta:missing-field 0 ()) (decoding-problem 'strict ""))
  (expect-equal nil (decoding-problem 'strict "" :check-required nil))
  (expect-equal nil (decoding-problem 'strict "08 01 10 02"))
  (loop for (text path) in '(("08 01 10 02 1a 02 08 01" (below)) ("08 01 10 02 22 02 08 01" (each))
                             ("08 01 10 02 2a 06 08 01 12 02 08 01" (mapped)))
        do (expect-equal (list 'protocol-beta:missing-field (length (hex text)) path)
                         (decoding-problem 'strict text)))
  (handler-case (decoded 'strict "08 01")
    (protocol-beta:missing-field (condition)
      (expect-equal 'also (protocol-beta:missing-field-name condition))
      (expect-equal "The required field also is missing at octet 2." (princ-to-string condition))))
  ;; In a message that has none itself
  (make-class 'lenient '(:name strict-inside :number 1 :field-type strict))
  (expect-equal '(protocol-beta:missing-field 4 (strict-inside)) (decoding-problem 'lenient "0a 02 08 01"))
  ;; In two pieces that merge
  (expect-equal nil (decoding-problem 'strict "08 01 10 02 1a 02 08 01 1a 02 10 02"))
  (expect-equal '(needed) (encoding-problem (make-instance 'strict :also 1)))
  (expect-equal '(below also)
                (encoding-problem (make-instance 'strict :needed 1 :also 1
                                                         :below (make-instance 'strict :needed 1))))
  (expect-equal '(8 5) (encoded (make-instance 'strict :needed 5) :check-required nil)))

;;; Oneofs

(deftest oneof-on-the-wire
    (:suite messages :claim "Of several members of a oneof, the last one read is set, and an unknown number of a closed enum sets none")
  (let ((message (decoded 'either "08 01 12 02 08 05")))
    (expect-equal 'second (protocol-beta:oneof-case message 'choice))
    (expect-equal 5 (int32 (either-second message)))
    (expect-equal '(18 2 8 5) (encoded message)))
  (expect-equal 'first (protocol-beta:oneof-case (decoded 'either "12 00 08 00") 'choice))
  (let ((message (decoded 'either "08 01 18 09")))
    (expect-equal 'first (protocol-beta:oneof-case message 'choice))
    (expect-equal '(24 9) (coerce (protocol-beta:unknown-fields message) 'list)))
  ;; The same message member merges
  (let ((message (decoded 'either "12 02 08 05 12 02 20 06")))
    (expect-equal '(5 6) (list (int32 (either-second message)) (uint32 (either-second message)))))
  ;; Another member in between starts it afresh
  (let ((message (decoded 'either "12 02 08 05 08 01 12 02 20 06")))
    (expect-equal '(0 6) (list (int32 (either-second message)) (uint32 (either-second message))))))

(deftest oneof-cases
    (:suite messages :claim "ONEOF-CASE names the member that is set, or none, and refuses a name that is no oneof")
  (let ((message (make-instance 'either)))
    (expect-equal nil (protocol-beta:oneof-case message 'choice))
    (setf (either-second message) nil)
    (expect-equal nil (protocol-beta:oneof-case message 'choice))
    (setf (either-first message) 0)
    (expect-equal 'first (protocol-beta:oneof-case message 'choice))
    (dolist (name '(first nil no-such-oneof))
      (expect-signals type-error (protocol-beta:oneof-case message name)))))

(deftest two-members-are-refused
    (:suite messages :claim "Two members of a oneof set behind the accessors' back can't be encoded")
  (expect-equal '(first) (encoding-problem (make-instance 'either :first 1 :third :small)))
  (expect-equal :none (encoding-problem (make-instance 'either :first 1 :second nil :apart 3))))

;;; Packed fields

(deftest both-forms-are-read
    (:suite messages :claim "Numbers are read packed and unpacked, and mixed, whichever way the field is written")
  (expect-equal #(1 2 3) (numbers (decoded 'many "0a 02 01 02 08 03")) :test #'equalp)
  (expect-equal #(1 2 3) (loose-numbers (decoded 'many "10 01 12 02 02 03")) :test #'equalp)
  (expect-equal #(:small :large) (sizes (decoded 'many "28 01 2a 01 02")) :test #'equalp)
  (expect-equal #(1) (halves (decoded 'many "3d 01 00 00 00")) :test #'equalp)
  (expect-equal #() (numbers (decoded 'many "0a 00")) :test #'equalp)
  (expect-equal '(protocol-beta:truncated-input 6 (halves))
                (decoding-problem 'many "3a 05 01 00 00 00 02"))
  (expect-equal nil (decoding-problem 'many "3a 04 01 00 00 00")))

(deftest added-to-what-is-there
    (:suite messages :claim "Decoding adds to a vector it can't extend by making one it can")
  (let ((message (make-instance 'many :numbers #(1 2))))
    (protocol-beta::add-value message (protocol-beta::find-field (find-class 'many) 'numbers) 3)
    (expect-equal #(1 2 3) (numbers message) :test #'equalp)))

;;; Enums

(deftest unknown-enum-numbers
    (:suite messages :claim "A number an open enum doesn't name stays a number, and one a closed enum doesn't have is an unknown field")
  (let ((message (decoded 'sample "88 01 09 90 01 09")))
    (expect-equal 9 (shade message))
    (expect (not (protocol-beta:field-set-p message 'size)))
    (expect-equal '(#x90 1 9) (coerce (protocol-beta:unknown-fields message) 'list))
    (expect-equal (coerce (hex "88 01 09 90 01 09") 'list) (encoded message)))
  ;; Packed ones become fields of their own.
  (let ((message (decoded 'many "2a 04 01 09 02 07 30 05 30 01")))
    (expect-equal #(:small :large) (sizes message) :test #'equalp)
    (expect-equal #(:small) (loose-sizes message) :test #'equalp)
    (expect-equal '(40 9 40 7 48 5) (coerce (protocol-beta:unknown-fields message) 'list)))
  (expect-equal '(protocol-beta:unknown-field 0 (size))
                (decoding-problem 'sample "90 01 09" :unknown-fields :error))
  (expect-equal '(protocol-beta:unknown-field 3 (sizes))
                (decoding-problem 'many "2a 02 01 09" :unknown-fields :error))
  (expect-equal #() (protocol-beta:unknown-fields
                      (decoded 'many "2a 02 01 09 30 05" :unknown-fields :discard)) :test #'equalp))

(deftest enum-values-are-written
    (:suite messages :claim "Keywords and numbers of an enum are written, if it has them or is open")
  (expect-equal '(136 1 2) (encoded (make-instance 'sample :shade :black)))
  (expect-equal :dark (shade (decoded 'sample "88 01 02")))
  (expect-equal '(136 1 9) (encoded (make-instance 'sample :shade 9)))
  (expect-equal '(144 1 2) (encoded (make-instance 'sample :size 2)))
  (dolist (message (list (make-instance 'sample :size 9) (make-instance 'sample :size :huge)))
    (expect-equal '(size) (encoding-problem message)))
  (dolist (value (list :huge 2147483648 nil "light"))
    (expect-equal '(shade) (encoding-problem (make-instance 'sample :shade value)))))

(deftest enums-are-defined
    (:suite messages :claim "An enum gives its values, numbers and keywords, and is a type")
  (expect-equal '((:none 0) (:light 1) (:dark 2) (:black 2) (:negative -1))
                (protocol-beta:enum-values 'shade))
  (expect-equal '(2 2 7 nil)
                (list (protocol-beta:enum-number 'shade :black) (protocol-beta:enum-number 'shade :dark)
                      (protocol-beta:enum-number 'shade 7) (protocol-beta:enum-number 'shade :huge)))
  (protocol-beta:ensure-enum 'aliased '((:first 1) (:second 1)))
  (expect-equal :first (protocol-beta:enum-keyword 'aliased 1))
  (expect-equal '(:dark nil)
                (list (protocol-beta:enum-keyword 'shade 2) (protocol-beta:enum-keyword 'shade 7)))
  (expect-equal '(t t nil) (mapcar (lambda (value) (and (typep value 'shade) t)) '(:dark 7 :huge)))
  (expect-equal '(t nil) (mapcar (lambda (value) (and (typep value 'size) t)) '(:small 1)))
  (expect (search "SIZE" (princ-to-string (protocol-beta::find-enum 'size))))
  (dolist (name '(no-such-enum 5))
    (expect-signals type-error (protocol-beta:enum-values name))))

(deftest bad-enums-are-refused
    (:suite messages :claim "An enum without values, with a value that isn't a keyword and an int32, or with one twice is refused")
  (dolist (numbered '(() ((:a)) ((a 1)) ((:a 2147483648)) ((:a 1) (:a 2)) (:a)))
    (expect-signals protocol-beta:invalid-field-definition
        (protocol-beta:ensure-enum 'bad-enum numbered)))
  (expect-signals type-error (protocol-beta:ensure-enum "size" '((:a 1)))))

(defclass changing-user (protocol-beta:message)
  ((value :accessor changing-value :initarg :value :number 1 :field-type changing-enum))
  (:metaclass protocol-beta:message-class)
  (:documentation "A message with an enum that a test redefines."))

(deftest enums-are-redefined
    (:suite messages :claim "A field sees the new values of an enum that was defined again")
  (protocol-beta:ensure-enum 'changing-enum '((:old 0)))
  (expect-equal :old (changing-value (decoded 'changing-user "08 00")))
  (protocol-beta:ensure-enum 'changing-enum '((:new 0) (:newer 1)))
  (expect-equal :new (changing-value (decoded 'changing-user "08 00")))
  (expect-equal '(8 1) (encoded (make-instance 'changing-user :value :newer))))

;;; Unknown fields

(deftest unknown-fields-are-kept
    (:suite messages :claim "Fields the class doesn't have are kept octet for octet, in order, and written back")
  (let ((text "f8 01 87 80 00 08 05 f2 01 02 01 02 1a 04 f8 01 01 00 fb 01 08 01 fc 01"))
    ;; The inner message ends with a tag of 0, so that is refused first.
    (expect-equal '(protocol-beta:invalid-tag 17 (inner)) (decoding-problem 'sample text)))
  (let ((message (decoded 'sample "f8 01 87 80 00 08 05 f2 01 02 01 02 1a 03 f8 01 01 fb 01 08 01 fc 01")))
    (expect-equal (hex "f8 01 87 80 00 f2 01 02 01 02 fb 01 08 01 fc 01")
                   (protocol-beta:unknown-fields message) :test #'equalp)
    (expect-equal (hex "f8 01 01") (protocol-beta:unknown-fields (inner message)) :test #'equalp)
    (expect-equal (coerce (hex "08 05 1a 03 f8 01 01 f8 01 87 80 00 f2 01 02 01 02 fb 01 08 01 fc 01") 'list)
                  (encoded message))))

(deftest unknown-fields-merge
    (:suite messages :claim "Unknown fields of two pieces of a message are kept from both")
  (expect-equal (hex "f8 01 01 f8 01 02")
                 (protocol-beta:unknown-fields
                  (inner (decoded 'sample "1a 03 f8 01 01 1a 03 f8 01 02"))) :test #'equalp)
  ;; The second piece has none.
  (let ((unknown (protocol-beta:unknown-fields (inner (decoded 'sample "1a 03 f8 01 01 1a 02 08 05")))))
    (expect-equal (hex "f8 01 01") unknown :test #'equalp)
    (expect (typep unknown '(simple-array (unsigned-byte 8) (*)))))
  (let* ((message (decoded 'sample "1a 07 1a 05 f8 01 01 08 05 1a 08 f8 01 02 1a 03 f8 01 03 1a 08 1a 03 f8 01 04 f8 01 05"))
         (outer (protocol-beta:unknown-fields (inner message)))
         (inner (protocol-beta:unknown-fields (inner (inner message)))))
    (expect-equal (hex "f8 01 02 f8 01 05") outer :test #'equalp)
    (expect-equal (hex "f8 01 01 f8 01 03 f8 01 04") inner :test #'equalp)
    (expect (typep outer '(simple-array (unsigned-byte 8) (*))))
    (expect (typep inner '(simple-array (unsigned-byte 8) (*))))))

(defun seconds (function)
  "How long a call to FUNCTION takes, in seconds."
  (let ((start (get-internal-real-time)))
    (funcall function)
    (/ (- (get-internal-real-time) start) internal-time-units-per-second)))

(deftest time-grows-with-the-size
    (:suite messages :claim "A message in very many pieces, each with an unknown field, takes time in proportion to its size, not to the square of that")
  (flet ((pieces (count)
           (let ((piece (concatenate 'vector (hex "1a 67 fa 01 64")
                                     (make-array 100 :initial-element 7)))
                 (octets (make-array (* 105 count) :element-type '(unsigned-byte 8))))
             (loop for start from 0 below (length octets) by 105
                   do (replace octets piece :start1 start))
             octets)))
    (let ((small (pieces 1000)) (large (pieces 8000)))
      ;; By the square, the large one would take eight times as long as eight small
      ;; ones.  Another program can hold up any one of the runs.
      (expect (loop repeat 3
                      thereis (< (seconds (lambda ()
                                            (protocol-beta:decode-message 'sample large)))
                                 (+ 1/10
                                    (* 3 (seconds (lambda ()
                                                    (loop repeat 8
                                                          do (protocol-beta:decode-message
                                                              'sample small))))))))))))

(deftest many-unknown-fields
    (:suite messages :claim "Thousands of unknown fields are kept in order")
  (let* ((octets (coerce (loop repeat 3000
                               for index from 0
                               append (list #xF8 1 (mod index 128)))
                         '(simple-array (unsigned-byte 8) (*)))))
    (expect-equal octets (protocol-beta:encode-message
                           (protocol-beta:decode-message 'sample octets)) :test #'equalp)))

(deftest unknown-fields-as-the-caller-says
    (:suite messages :claim "Unknown fields can be discarded or refused, with the number and place of the first")
  (expect-equal '(8 5) (encoded (decoded 'sample "f8 01 01 08 05" :unknown-fields :discard)))
  (expect-equal '(protocol-beta:unknown-field 4 (inner))
                (decoding-problem 'sample "1a 05 08 01 f8 01 01" :unknown-fields :error))
  (handler-case (decoded 'sample "f8 01 01" :unknown-fields :error)
    (protocol-beta:unknown-field (condition)
      (expect-equal 31 (protocol-beta:unknown-field-number condition))
      (expect-equal "Field number 31 is unknown, or has an unknown value, at octet 0."
                    (princ-to-string condition))))
  (expect-equal '(protocol-beta:unknown-field 2 (by-number))
                (decoding-problem 'maps "0a 02 18 01" :unknown-fields :error))
  (expect-equal nil (decoding-problem 'maps "0a 02 18 01"))
  (expect-signals type-error (decoded 'sample "" :unknown-fields :ignore)))

(deftest unknown-fields-is-a-name-like-any-other
    (:suite messages :claim "A field may be called UNKNOWN-FIELDS, the name of the function")
  (make-class 'with-unknown '(:name protocol-beta:unknown-fields :number 1 :field-type :int32))
  (let ((message (protocol-beta:decode-message 'with-unknown (hex "08 01 10 02"))))
    (expect-equal 1 (slot-value message 'protocol-beta:unknown-fields))
    (expect (equalp (hex "10 02") (protocol-beta:unknown-fields message)))
    (expect-equal '(8 1 16 2) (encoded message))))

(deftest unknown-fields-can-be-set
    (:suite messages :claim "Unknown fields can be replaced by other fields or removed, and by nothing else")
  (let ((message (decoded 'sample "f8 01 01")))
    (setf (protocol-beta:unknown-fields message) '#(#xF8 1 2))
    (expect-equal '(#xF8 1 2) (encoded message))
    (expect-signals protocol-beta:truncated-input
        (setf (protocol-beta:unknown-fields message) (octets #xF8)))
    (expect-equal '(#xF8 1 2) (encoded message))
    (setf (protocol-beta:unknown-fields message) nil)
    (expect-equal #() (protocol-beta:unknown-fields message) :test #'equalp)
    (expect-equal '() (encoded message)))
  (expect-signals type-error (protocol-beta:unknown-fields 5)))

(deftest other-wire-types-are-unknown
    (:suite messages :claim "A known field with a wire type it can't have is kept as an unknown one")
  (dolist (text '("0d 01 00 00 00" "12 01 61 10 01" "18 01" "83 01 84 01" "0a 01 01"))
    (let ((message (decoded 'sample text)))
      (expect (plusp (length (protocol-beta:unknown-fields message))))
      (expect-equal (coerce (hex text) 'list) (encoded message))))
  (expect-equal '(24 1) (coerce (protocol-beta:unknown-fields (decoded 'many "18 01")) 'list))
  (expect-equal '(8 1) (coerce (protocol-beta:unknown-fields (decoded 'maps "08 01")) 'list))
  (expect-equal '(10 0) (coerce (protocol-beta:unknown-fields (decoded 'grouped "0a 00")) 'list)))

;;; Text

(deftest strings-that-are-not-utf-8
    (:suite messages :claim "Octets that aren't UTF-8 are refused, or come as octets where the field doesn't verify them")
  (expect-equal '(protocol-beta:invalid-utf-8 1 (text)) (decoding-problem 'sample "12 01 ff"))
  (let ((message (decoded 'sample "9a 01 01 ff")))
    (expect-equal (octets 255) (loose message) :test #'equalp)
    (expect-equal '(#x9A 1 1 #xFF) (encoded message)))
  (expect-equal '(protocol-beta:invalid-utf-8 2 (loose))
                (decoding-problem 'sample "9a 01 01 ff" :strict-utf-8 t))
  (expect-equal "a" (loose (decoded 'sample "9a 01 01 61")))
  (expect-equal '(text) (encoding-problem (make-instance 'sample :text (octets 97)))))

;;; Maps

(deftest entries-of-maps
    (:suite messages :claim "A map's entry may lack its key or value, the last of equal keys wins, and its message value merges")
  (expect-equal "" (gethash 0 (by-number (decoded 'maps "0a 00")) :none))
  (expect-equal "a" (gethash 0 (by-number (decoded 'maps "0a 03 12 01 61"))))
  (expect-equal "b" (gethash 1 (by-number (decoded 'maps "0a 05 08 02 12 01 61 0a 05 12 01 62 08 02"))))
  (expect (typep (gethash "" (by-text (decoded 'maps "12 00"))) 'sample))
  (expect-equal :none (gethash nil (by-flag (decoded 'maps "1a 00"))))
  (let ((sample (gethash "" (by-text (decoded 'maps "12 08 12 02 08 01 12 02 20 02")))))
    (expect-equal '(1 2) (list (int32 sample) (uint32 sample))))
  (expect-equal 1 (hash-table-count (by-text (decoded 'maps "12 04 12 02 08 01 12 04 12 02 20 02")))))

(deftest entries-that-do-not-fit
    (:suite messages :claim "An entry whose key isn't UTF-8 or whose value a closed enum lacks is kept whole as an unknown field")
  (dolist (text '("22 04 08 01 10 09" "2a 06 0a 01 ff 12 01 61"))
    (let ((message (decoded 'maps text)))
      (expect-equal 0 (+ (hash-table-count (by-size message)) (hash-table-count (loosely message))))
      (expect-equal (coerce (hex text) 'list) (encoded message))))
  (expect-equal '(protocol-beta:unknown-field 0 (by-size))
                (decoding-problem 'maps "22 04 08 01 10 09" :unknown-fields :error))
  (expect-equal (octets 255) (gethash "a" (loosely (decoded 'maps "2a 06 0a 01 61 12 01 ff"))) :test #'equalp)
  (expect-equal '(protocol-beta:invalid-utf-8 6 (loosely))
                (decoding-problem 'maps "2a 06 0a 01 61 12 01 ff" :strict-utf-8 t)))

(deftest keys-are-sorted
    (:suite messages :claim "Entries are written by key: numbers by size, strings by code point, and false before true")
  (flet ((keys (class accessor message)
           (declare (ignore class))
           (let ((octets (protocol-beta:encode-message message)))
             ;; The order of the entries, from where each value's octet stands
             (sort (loop for value being the hash-values of (funcall accessor message)
                         collect value)
                   #'< :key (lambda (value)
                              (search (utf-8 value) octets))))))
    (expect-equal '("a" "b" "c" "d")
                  (keys 'maps #'by-number (make-instance 'maps :by-number (table 10 "d" -10 "a" 9 "c" -9 "b"))))
    (expect-equal '("1" "2" "3" "4" "5")
                  (keys 'maps #'loosely
                        (make-instance 'maps
                                       :loosely (table (string (code-char #xFF5E)) "4" "b" "3" "ab" "2" "a" "1"
                                                       (string (code-char (1- char-code-limit)))
                                                       "5")))))
  (dolist (table (list (table t :dark nil :light) (table nil :light t :dark)))
    (expect-equal (coerce (hex "1a 04 08 00 10 01 1a 04 08 01 10 02") 'list)
                  (encoded (make-instance 'maps :by-flag table)))))

;;; Groups

(deftest groups-have-ends
    (:suite messages :claim "A group ends with its own number, inside the message it is in")
  (expect-equal '(protocol-beta:invalid-tag 3 (one)) (decoding-problem 'grouped "0b 08 01 14"))
  (expect-equal '(protocol-beta:truncated-input 3 (one)) (decoding-problem 'grouped "0b 08 01"))
  (expect-equal '(protocol-beta:invalid-tag 0 ()) (decoding-problem 'grouped "0c"))
  (expect-equal 1 (int32 (one (decoded 'grouped "0b 08 01 0c")))))

;;; Limits and broken input

(deftest decoding-has-limits
    (:suite messages :claim "Input too large or too deeply nested is refused, whether its fields are known or not")
  (expect-equal '(protocol-beta:limit-exceeded 0 ()) (decoding-problem 'sample "08 01 08 01" :max-size 3))
  (expect-equal nil (decoding-problem 'sample "08 01 08 01" :max-size 4))
  (expect-equal nil (decoding-problem 'sample "08 01" :max-size nil))
  (expect-equal nil (decoding-problem 'sample "1a 02 1a 00" :max-depth 2))
  (expect-equal '(protocol-beta:limit-exceeded 4 (inner inner))
                (decoding-problem 'sample "1a 02 1a 00" :max-depth 1))
  (expect-equal '(protocol-beta:limit-exceeded 2 (one inner))
                (let ((problem (decoding-problem 'grouped "0b 1a 00 0c" :max-depth 1)))
                  (list (first problem) (1- (second problem)) (third problem))))
  (expect-equal '(protocol-beta:limit-exceeded 1 (one)) (decoding-problem 'grouped "0b 0c" :max-depth 0))
  (flet ((nested (depth)
           (let ((octets (octets)))
             (loop repeat depth
                   do (setf octets (written (lambda (writer)
                                              (protocol-beta::write-octets writer octets)
                                              (protocol-beta::write-varint writer (length octets))
                                              (protocol-beta::write-tag writer 3 2)))))
             octets)))
    (expect (protocol-beta:decode-message 'sample (nested 100)))
    (expect-signals protocol-beta:limit-exceeded (protocol-beta:decode-message 'sample (nested 101)))))

(deftest encoding-has-limits
    (:suite messages :claim "A message too large, too deeply nested or inside itself can't be encoded")
  (expect-equal '(int32) (encoding-problem (make-instance 'sample :int32 150) :max-size 2))
  (expect-equal :none (encoding-problem (make-instance 'sample :int32 150) :max-size 3))
  (let ((message (make-instance 'sample :inner (make-instance 'sample))))
    (expect-equal :none (encoding-problem message :max-depth 1))
    (expect-equal '(inner) (encoding-problem message :max-depth 0))
    (setf (inner (inner message)) message)
    (expect-equal 101 (length (encoding-problem message))))
  (expect-equal '(one) (encoding-problem (make-instance 'grouped :one (make-instance 'sample)) :max-depth 0)))

(deftest broken-input-is-refused
    (:suite messages :claim "Input that ends early, or whose lengths go past the message they are in, is refused where it goes wrong")
  (loop for (text . problem) in '(("08" protocol-beta:truncated-input 1 (int32))
                                  ("12 05 61" protocol-beta:truncated-input 2 (text))
                                  ("1a 02 12 01 61" protocol-beta:truncated-input 4 (inner text))
                                  ("1a 01 08 01" protocol-beta:truncated-input 3 (inner int32))
                                  ("4d 01 02" protocol-beta:truncated-input 1 (fixed32))
                                  ("00" protocol-beta:invalid-tag 0 ())
                                  ("0e" protocol-beta:invalid-tag 0 ())
                                  ("f2 01 ff ff ff ff ff ff ff ff ff 01" protocol-beta:truncated-input 12 ())
                                  ("08 ff ff ff ff ff ff ff ff ff 02" protocol-beta:invalid-varint 1 (int32)))
        do (expect-equal problem (decoding-problem 'sample text) :description text)))

(deftest part-of-a-vector
    (:suite messages :claim "A message can be read from part of a vector of any kind, with positions in the whole")
  (let ((octets (hex "ff 08 05 ff")))
    (expect-equal 5 (int32 (protocol-beta:decode-message 'sample octets :start 1 :end 3)))
    (expect-equal 5 (int32 (protocol-beta:decode-message
                            (find-class 'sample) (coerce octets '(vector t)) :start 1 :end 3)))
    (handler-case (protocol-beta:decode-message 'sample octets :start 1 :end 2)
      (protocol-beta:truncated-input (condition)
        (expect-equal 2 (protocol-beta:decode-error-position condition)))))
  (dolist (class '(standard-object no-such-class protocol-beta:message 5))
    (expect-signals type-error (protocol-beta:decode-message class (octets))))
  (expect-signals type-error (protocol-beta:encode-message 5)))

;;; Values the encoder refuses

(deftest wrong-values-are-refused
    (:suite messages :claim "A value that its field can't hold is an ENCODE-ERROR with the value and the path to it")
  (loop for (name . values) in `((int32 2147483648 -2147483649 1.0 nil "1") (uint32 -1 4294967296)
                                 (int64 ,(ash 1 63)) (uint64 -1 ,(ash 1 64)) (sint32 2147483648)
                                 (sint64 ,(ash 1 63)) (fixed32 -1 4294967296) (fixed64 ,(ash 1 64))
                                 (sfixed32 2147483648) (sfixed64 ,(ash 1 63))
                                 (single "1" ,(expt 10 40) :zero nil) (twice #c(1 1) ,(expt 10 400))
                                 (flag 0 1 :true) (text 5 :text #\a) (raw "abc" #(256) (1 2) 5)
                                 (loose 5 #(256)) (inner 5 :inner ,(make-instance 'many)))
        do (dolist (value values)
             (let ((message (make-instance 'sample)))
               (setf (slot-value message name) value)
               (handler-case (progn (encoded (make-instance 'many :samples (list message)))
                                    (expect-equal value :refused :description name))
                 (protocol-beta:encode-error (condition)
                   (expect-equal (list 'samples name) (protocol-beta:encode-error-path condition))
                   (expect (eql value (protocol-beta:encode-error-value condition))))))))
  (dolist (message (list (make-instance 'many :numbers 5) (make-instance 'many :numbers '(1 nil))))
    (expect-equal '(numbers) (encoding-problem message)))
  (expect-equal '(texts) (encoding-problem (make-instance 'many :texts "abc")))
  (expect-equal '(raw) (encoding-problem (make-instance 'implicit :raw 5)))
  (expect-equal '(twice) (encoding-problem (make-instance 'implicit :twice "1")))
  (expect-equal '(by-number) (encoding-problem (make-instance 'maps :by-number '((1 "a")))))
  (dolist (table (list (table 1 2) (table "a" "b") (table 2147483648 "a")))
    (expect-equal '(by-number) (encoding-problem (make-instance 'maps :by-number table)))))

(deftest numbers-are-rounded-to-their-field
    (:suite messages :claim "Any real number is written to a float field as the nearest float")
  (expect-equal '(#x6D 0 0 0 #x3F) (encoded (make-instance 'sample :single 1/2)))
  (expect-equal '(#x6D #xCD #xCC #xCC #x3D) (encoded (make-instance 'sample :single 0.1d0)))
  (expect-equal '(#x6D 0 0 #x80 #x7F) (encoded (make-instance 'sample :single :infinity)))
  (expect-equal '(#x71 0 0 0 0 0 0 #xF0 #x3F) (encoded (make-instance 'sample :twice 1))))
