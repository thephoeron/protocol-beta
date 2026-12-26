;;;; t/extensions.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta-test)

;;; Extensions, the MessageSet encoding, and merging.

(defsuite extensions :parent all
  :documentation "Extensions, MessageSets and merging.")

(defclass extended (protocol-beta:message)
  ((plain :accessor plain :initarg :plain :number 5 :field-type :int32))
  (:metaclass protocol-beta:message-class)
  (:documentation "A message that tests extend."))

(defclass extended-below (extended)
  ((extra :accessor extended-extra :number 6 :field-type :int32))
  (:metaclass protocol-beta:message-class)
  (:documentation "A class below it."))

(protocol-beta:ensure-extension 'small 'extended :number 1 :field-type :int32 :default 7)
(protocol-beta:ensure-extension 'plain 'extended :number 100 :field-type 'sample)
(protocol-beta:ensure-extension 'listed (find-class 'extended)
                                :number 101 :field-type :sint32 :label :repeated)
(protocol-beta:ensure-extension 'tabled 'extended :number 102 :field-type '(:map :string :int32))

(defclass item-set (protocol-beta:message)
  ()
  (:metaclass protocol-beta:message-class)
  (:message-set t)
  (:documentation "A MessageSet."))

(protocol-beta:ensure-extension 'as-sample 'item-set :number 1000 :field-type 'sample)
(protocol-beta:ensure-extension 'as-set 'item-set :number 2147483646 :field-type 'item-set)

(defclass item-set-below (item-set)
  ()
  (:metaclass protocol-beta:message-class)
  (:documentation "A class below a MessageSet."))

(deftest extensions-have-values
    (:suite extensions :claim "An extension is read, set, asked for and cleared by name, apart from a field with the same name")
  (let ((message (make-instance 'extended :plain 1)))
    (expect-equal '(7 nil) (list (protocol-beta:extension message 'small)
                                 (protocol-beta:extension message 'plain)))
    (expect (not (protocol-beta:extension-set-p message 'small)))
    (expect (eq message (protocol-beta:clear-extension message 'small)))
    (setf (protocol-beta:extension message 'small) 0
          (protocol-beta:extension message 'plain) (make-instance 'sample :int32 3))
    (expect-equal 0 (protocol-beta:extension message 'small))
    (expect-equal 1 (plain message))
    (expect (protocol-beta:extension-set-p message 'small))
    (vector-push-extend -1 (protocol-beta:extension message 'listed))
    (setf (gethash "a" (protocol-beta:extension message 'tabled)) 2)
    ;; In order of number, among the fields
    (expect-equal (coerce (hex "08 00 28 01 a2 06 02 08 03 aa 06 01 01 b2 06 05 0a 01 61 10 02") 'list)
                  (encoded message))
    (expect (same-message-p message (protocol-beta:decode-message
                                     'extended (protocol-beta:encode-message message))))
    (protocol-beta:clear-extension message 'plain)
    (expect (not (protocol-beta:extension-set-p message 'plain)))
    (expect (protocol-beta:field-set-p message 'plain))
    (expect-equal nil (protocol-beta:oneof-case (make-instance 'either) 'choice))
    (expect-signals type-error (protocol-beta:extension message 'no-such-extension))
    (expect-signals type-error (protocol-beta:field-set-p message 'small))
    (expect-signals type-error (setf (protocol-beta:extension (make-instance 'sample) 'small) 1))))

(deftest subclasses-have-extensions
    (:suite extensions :claim "A class below an extended one has its extensions")
  (let ((message (make-instance 'extended-below)))
    (setf (protocol-beta:extension message 'small) 2 (extended-extra message) 3)
    (expect-equal '(8 2 48 3) (encoded message)))
  ;; One of its own with the same name counts, as with slots.
  (defclass extended-again (extended)
    ()
    (:metaclass protocol-beta:message-class))
  (protocol-beta:ensure-extension 'small 'extended-again :number 7 :field-type :int32)
  (expect-equal '(56 1) (let ((message (make-instance 'extended-again)))
                          (setf (protocol-beta:extension message 'small) 1)
                          (encoded message)))
  (expect-equal '(8 1) (let ((message (make-instance 'extended)))
                         (setf (protocol-beta:extension message 'small) 1)
                         (encoded message)))
  (defclass no-set (protocol-beta:message)
    ()
    (:metaclass protocol-beta:message-class)
    (:message-set nil))
  (expect (not (protocol-beta::message-set-class-p (find-class 'no-set))))
  ;; A class below a MessageSet is one.
  (let ((message (make-instance 'item-set-below)))
    (setf (protocol-beta:extension message 'as-sample) (make-instance 'sample))
    (expect-equal '(11 16 232 7 26 0 12) (encoded message))))

(deftest unknown-extensions-are-kept
    (:suite extensions :claim "An extension the program doesn't have is an unknown field until it is defined")
  ;; New each time, so that the test can be run again
  (setf (find-class 'later-extended) nil)
  (make-class 'later-extended)
  (let ((octets (hex "a2 06 01 61")))
    (expect (equalp octets (protocol-beta:unknown-fields
                            (protocol-beta:decode-message 'later-extended octets))))
    (protocol-beta:ensure-extension 'later 'later-extended :number 100 :field-type :string)
    (expect-equal "a" (protocol-beta:extension (protocol-beta:decode-message 'later-extended octets)
                                               'later))
    ;; Defined again, it changes.
    (protocol-beta:ensure-extension 'later 'later-extended :number 100 :field-type :bytes)
    (expect (equalp (octets 97) (protocol-beta:extension
                                 (protocol-beta:decode-message 'later-extended octets) 'later)))
    ;; The extensions of a class outlive its redefinition.
    (make-class 'later-extended (slot-specification 'later-a 1 :int32))
    (expect-equal '(8 1 162 6 1 97)
                  (let ((message (make-instance 'later-extended :later-a 1)))
                    (setf (protocol-beta:extension message 'later) (octets 97))
                    (encoded message)))))

(deftest bad-extensions-are-refused
    (:suite extensions :claim "An extension that is no valid field, or has a field's number, is refused and changes nothing")
  (loop for (class . options) in '((extended :number 5 :field-type :int32)
                                   (extended :number 100 :field-type :int32)
                                   (extended :number 0 :field-type :int32)
                                   (extended :number 536870912 :field-type :int32)
                                   (extended :number 200 :field-type :int32 :label :required)
                                   (item-set :number 5 :field-type :int32)
                                   (item-set :number 5 :field-type sample :label :repeated)
                                   (item-set :number 5 :field-type (:map :int32 sample))
                                   (item-set :number 2147483647 :field-type sample))
        do (expect-signals protocol-beta:invalid-field-definition
               (apply #'protocol-beta:ensure-extension 'refused class options)))
  (expect-signals type-error (protocol-beta:extension (make-instance 'extended) 'refused))
  (expect-signals type-error
      (protocol-beta:ensure-extension nil 'extended :number 200 :field-type :int32))
  (expect-signals type-error
      (protocol-beta:ensure-extension 'refused 'standard-object :number 200 :field-type :int32))
  ;; A MessageSet has no fields.
  (defclass bad-set (item-set)
    ((field :number 5 :field-type sample))
    (:metaclass protocol-beta:message-class))
  (expect-signals protocol-beta:invalid-field-definition
      (protocol-beta:encode-message (make-instance 'bad-set))))

(deftest extensions-come-from-schemas
    (:suite extensions :claim "LOAD-SCHEMA defines extensions, named by the message they are written in, with their options")
  (load-text "package pb_test.ext; message M { extensions 10 to 20; extend M { repeated int32 inner_one = 11; } } extend M { optional group GroupOne = 10 { optional int32 a = 1; } optional string text = 12 [default = 'x']; } message S { option message_set_wire_format = true; extensions 4 to max; } extend S { optional M m = 2000000000; }")
  (flet ((name (name) (find-name name "PB-TEST.EXT")))
    (let ((message (make-instance (name "M"))) (set (make-instance (name "S"))))
      (expect-equal "x" (protocol-beta:extension message (name "TEXT")))
      (setf (protocol-beta:extension message (name "M.INNER-ONE")) '(1 2)
            (protocol-beta:extension message (name "GROUPONE"))
            (make-instance (name "GROUP-ONE") :a 3)
            (protocol-beta:extension set (name "M")) (make-instance (name "M")))
      (expect-equal (coerce (hex "53 08 03 54 58 01 58 02") 'list) (encoded message))
      (expect-equal (coerce (hex "0b 10 80 a8 d6 b9 07 1a 00 0c") 'list) (encoded set)))))

(deftest clashing-extensions-are-refused
    (:suite extensions :claim "Extensions of one message with one number, from schemas that don't know each other, are refused by name")
  (load-text "package pb_test.clash1; message M { extensions 1 to 5; }")
  (flet ((problem (package)
           (handler-case
               (progn (protocol-beta:load-schema
                       "use.proto" :sources (list '("test.proto" "package pb_test.clash1; message M { extensions 1 to 5; }")
                                                  (list "use.proto" (format nil "package ~A; import 'test.proto'; extend pb_test.clash1.M { optional int32 e = 1; }" package))))
                      nil)
             (protocol-beta:schema-error (condition) (princ-to-string condition)))))
    (expect-equal nil (problem "pb_test.clash2"))
    (expect-equal "use.proto:1:87: The extension \"pb_test.clash3.e\" can't be used: it has the number of PB-TEST.CLASH2:E."
                  (problem "pb_test.clash3"))))

;;; MessageSet

(deftest message-sets-are-read
    (:suite extensions :claim "An item of a MessageSet is read in any order, the first of each part counts, and one message merges with the next")
  (flet ((int32-of (text) (int32 (protocol-beta:extension (decoded 'item-set text) 'as-sample))))
    (dolist (text '("0b 10 e8 07 1a 02 08 05 0c" "0b 1a 02 08 05 10 e8 07 0c"
                    "0b 10 e8 07 10 e9 07 1a 02 08 05 1a 02 08 06 0c" "0b 20 01 10 e8 07 1a 02 08 05 0c"
                    ;; As a field of its own number
                    "c2 3e 02 08 05"))
      (expect-equal 5 (int32-of text) :description text)))
  (let ((sample (protocol-beta:extension
                 (decoded 'item-set "0b 10 e8 07 1a 02 08 05 0c 0b 10 e8 07 1a 02 20 06 0c") 'as-sample)))
    (expect-equal '(5 6) (list (int32 sample) (uint32 sample))))
  (expect-equal (coerce (hex "0b 10 e8 07 1a 02 08 05 0c") 'list) (encoded (decoded 'item-set "c2 3e 02 08 05"))))

(deftest unknown-items-are-kept
    (:suite extensions :claim "An item with an unknown number, or without one of its parts, is kept whole, and its message isn't read")
  (dolist (text '("0b 10 e9 07 1a 02 00 63 0c" "0b 10 e8 07 0c" "0b 1a 00 0c" "0b 0c" "10 01"))
    (let ((message (decoded 'item-set text)))
      (expect-equal (coerce (hex text) 'list) (coerce (protocol-beta:unknown-fields message) 'list))
      (expect-equal (coerce (hex text) 'list) (encoded message))))
  (expect-equal '(protocol-beta:unknown-field 0 ())
                (decoding-problem 'item-set "0b 10 e9 07 1a 00 0c" :unknown-fields :error)))

(deftest broken-items-are-refused
    (:suite extensions :claim "An item that is cut short, ends with another number, nests too deeply or holds a broken message is refused")
  (loop for (text . problem) in '(("0b 10 e8 07" protocol-beta:truncated-input 4 ())
                                  ("0b 14" protocol-beta:invalid-tag 1 ())
                                  ("0b 10 e8 07 1a 05 0c" protocol-beta:truncated-input 6 ())
                                  ("0b 1a 01 08 10 e8 07 0c" protocol-beta:truncated-input 4 (as-sample int32)))
        do (expect-equal problem (decoding-problem 'item-set text) :description text))
  (let ((message (make-instance 'item-set)))
    (setf (protocol-beta:extension message 'as-set) (make-instance 'item-set))
    (let ((octets (protocol-beta:encode-message message)))
      (expect (protocol-beta:decode-message 'item-set octets :max-depth 1))
      (expect-signals protocol-beta:limit-exceeded
          (protocol-beta:decode-message 'item-set octets :max-depth 0)))
    (setf (protocol-beta:extension message 'as-set) message)
    (expect-signals protocol-beta:encode-error (protocol-beta:encode-message message))))

;;; Merging

(deftest merging-follows-the-rules
    (:suite extensions :claim "Merging replaces single values, adds repeated ones and entries, and merges messages and unknown fields")
  (flet ((merged (class first second)
           (encoded (protocol-beta:merge-message (decoded class first) (decoded class second))
                    :check-required nil)))
    (loop for (class first second result)
            in '((sample "08 01 12 01 61" "08 02 78 00" "08 02 12 01 61 78 00")
                 (sample "1a 02 08 01" "1a 02 20 02" "1a 04 08 01 20 02")
                 (sample "f8 01 01" "f8 01 02" "f8 01 01 f8 01 02")
                 (many "0a 01 01" "0a 01 02" "0a 02 01 02")
                 (many "" "22 02 08 01" "22 02 08 01")
                 (maps "0a 05 08 02 12 01 61 0a 05 08 04 12 01 62" "0a 05 08 04 12 01 63"
                  "0a 05 08 02 12 01 61 0a 05 08 04 12 01 63")
                 (many "22 00" "22 02 08 01" "22 00 22 02 08 01")
                 (either "08 01" "12 00" "12 00") (either "12 02 08 01" "12 02 20 02" "12 04 08 01 20 02")
                 (strict "08 01" "10 02" "08 01 10 02"))
          do (expect-equal (coerce (hex result) 'list)
                           (let ((first (apply #'decoded class first '(:check-required nil)))
                                 (second (apply #'decoded class second '(:check-required nil))))
                             (encoded (protocol-beta:merge-message first second)))
                           :description result))
    (expect-equal '(8 5) (merged 'sample "08 05" "")))
  (let ((implicit (make-instance 'implicit :number 5)))
    (protocol-beta:merge-message implicit (make-instance 'implicit :number 0))
    (expect-equal 5 (implicit-number implicit)))
  (expect-equal 'sample (handler-case (protocol-beta:merge-message (make-instance 'sample) (make-instance 'many))
                          (type-error (condition) (type-error-expected-type condition))))
  (expect-signals type-error (protocol-beta:merge-message (make-instance 'sample) nil))
  (expect-signals type-error
      (protocol-beta:merge-message (make-instance 'many) (make-instance 'many :samples '(5))))
  ;; Values that the caller made
  (expect-equal '(10 4 1 2 3 4)
                (encoded (protocol-beta:merge-message (make-instance 'many :numbers '(1 2))
                                                      (make-instance 'many :numbers #(3 4))))))

(deftest merged-messages-share-nothing
    (:suite extensions :claim "Changing what was merged from changes nothing in the message it was merged into")
  (let* ((source (make-instance 'many :texts (list (copy-seq "abc"))
                                      :samples (list (make-instance 'sample :int32 1))))
         (target (protocol-beta:merge-message (make-instance 'many) source)))
    (setf (char (first (texts source)) 0) #\X
          (int32 (first (samples source))) 2)
    (expect-equal "abc" (aref (texts target) 0))
    (expect-equal 1 (int32 (aref (samples target) 0))))
  (let* ((source (make-instance 'maps :by-text (table "k" (make-instance 'sample :int32 1))))
         (target (protocol-beta:merge-message (make-instance 'maps) source)))
    (setf (int32 (gethash "k" (by-text source))) 2)
    (expect-equal 1 (int32 (gethash "k" (by-text target))))))

(deftest merging-with-itself
    (:suite extensions :claim "A message merged into itself has its repeated values twice")
  (let ((message (decoded 'many "0a 02 01 02")))
    (expect-equal '(10 4 1 2 1 2) (encoded (protocol-beta:merge-message message message)))))

(deftest merging-is-joining
    (:suite extensions :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "Merging two messages gives what decoding their encodings one after the other gives")
  (with-factors ((seed (unsigned 60)))
    (let* ((prng (make-prng seed))
           (classes (mapcar #'find-class (all-types)))
           (class (nth (prng-below prng (length classes)) classes))
           (first (random-message prng class 2))
           (second (random-message prng class 2))
           (joined (concatenate '(simple-array (unsigned-byte 8) (*))
                                (protocol-beta:encode-message first)
                                (protocol-beta:encode-message second))))
      (expect (same-message-p (protocol-beta:decode-message class joined)
                              (protocol-beta:merge-message first second))))))
