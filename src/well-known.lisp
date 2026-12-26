;;;; src/well-known.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; Google's well-known types: what their messages mean in Lisp.  Their classes
;;; come from well-known-types.lisp.  A schema that is loaded into a package of
;;; the caller's choice makes others with the same schema names, so a type is
;;; told by that name, and its fields by their numbers.

(defparameter *well-known-kinds*
  (let ((kinds (make-hash-table :test 'equal)))
    (loop for (name kind) in '(("Any" :any) ("Duration" :duration) ("Empty" :empty)
                               ("FieldMask" :field-mask) ("ListValue" :list-value)
                               ("Struct" :struct) ("Timestamp" :timestamp) ("Value" :value)
                               ("BoolValue" :wrapper) ("BytesValue" :wrapper)
                               ("DoubleValue" :wrapper) ("FloatValue" :wrapper)
                               ("Int32Value" :wrapper) ("Int64Value" :wrapper)
                               ("StringValue" :wrapper) ("UInt32Value" :wrapper)
                               ("UInt64Value" :wrapper))
          do (setf (gethash (concatenate 'string "google.protobuf." name) kinds) kind))
    kinds)
  "What the well-known types that JSON writes in a form of their own are, by name.")

(defun well-known-kind (class)
  "What the message class CLASS is among the well-known types, or NIL."
  (values (gethash (class-schema-name class) *well-known-kinds*)))

(defun refuse-value (value control &rest arguments)
  "Signal INVALID-VALUE for VALUE.  CONTROL and ARGUMENTS say what is wrong."
  (error 'invalid-value :value value :reason (apply #'format nil control arguments)))

(defun numbered-value (message number)
  "The value of the field NUMBER of MESSAGE."
  (field-value message (find-field-numbered (class-of message) number)))

(defun set-numbered-value (message number value)
  "Set the field NUMBER of MESSAGE to VALUE, and return MESSAGE."
  (let ((field (find-field-numbered (class-of message) number)))
    (setf (field-value message field) value)
    (when (field-oneof field)
      (clear-oneof-siblings message (field-name field)))
    message))

(defun numbered-class (class number)
  "The class of the messages that the field NUMBER of the message class CLASS holds."
  (let* ((field (find-field-numbered class number))
         (value-field (or (field-value-field field) field)))
    (resolve-field value-field)
    (field-referent value-field)))

;;; Times and durations

(defconstant +unix-epoch+ 2208988800
  "The universal time at which the seconds of a Timestamp start.")

(defconstant +minimum-timestamp+ -62135596800
  "The seconds of the first Timestamp, 0001-01-01T00:00:00Z.")

(defconstant +maximum-timestamp+ 253402300799
  "The seconds of the last Timestamp, but for its nanoseconds: 9999-12-31T23:59:59Z.")

(defconstant +maximum-duration+ 315576000000
  "The most seconds in a Duration, about 10,000 years.")

(defconstant +nanoseconds+ 1000000000
  "The nanoseconds in a second.")

(defun check-timestamp (value seconds nanoseconds)
  "Signal INVALID-VALUE for VALUE unless SECONDS since the start of 1970 and
NANOSECONDS make a Timestamp."
  (unless (typep seconds `(integer ,+minimum-timestamp+ ,+maximum-timestamp+))
    (refuse-value value "a Timestamp is from the year 1 to the year 9999"))
  (unless (typep nanoseconds `(integer 0 (,+nanoseconds+)))
    (refuse-value value "a Timestamp has from 0 to 999,999,999 nanoseconds")))

(defun check-duration (value seconds nanoseconds)
  "Signal INVALID-VALUE for VALUE unless SECONDS and NANOSECONDS make a Duration."
  (unless (typep seconds `(integer ,(- +maximum-duration+) ,+maximum-duration+))
    (refuse-value value "a Duration has at most 315,576,000,000 seconds"))
  (unless (typep nanoseconds `(integer (,(- +nanoseconds+)) (,+nanoseconds+)))
    (refuse-value value "a Duration has at most 999,999,999 nanoseconds"))
  (when (minusp (* seconds nanoseconds))
    (refuse-value value "the seconds and nanoseconds of a Duration have the same sign")))

(defun time-parts (message check)
  "The seconds and nanoseconds of MESSAGE, a Timestamp or a Duration, which the
function CHECK has looked at."
  (let ((seconds (numbered-value message 1))
        (nanoseconds (numbered-value message 2)))
    (funcall check message seconds nanoseconds)
    (values seconds nanoseconds)))

(defun time-message (class seconds nanoseconds)
  "A message of CLASS, a Timestamp or a Duration, with SECONDS and NANOSECONDS."
  (set-numbered-value (set-numbered-value (make-instance class) 1 seconds) 2 nanoseconds))

(defun timestamp-message (class time nanoseconds)
  "The Timestamp, of CLASS, for the universal time TIME and NANOSECONDS after it."
  (unless (integerp time)
    (refuse-value time "a Timestamp is made of a universal time, an integer"))
  (let ((seconds (- time +unix-epoch+)))
    (check-timestamp time seconds nanoseconds)
    (time-message class seconds nanoseconds)))

(defun duration-message (class duration)
  "The Duration, of CLASS, nearest to DURATION, a number of seconds."
  (unless (or (rationalp duration)
              (and (floatp duration) (eq (classify-float duration) :finite)))
    (refuse-value duration "a Duration is made of a number of seconds"))
  (multiple-value-bind (seconds nanoseconds)
      (truncate (round (* (rational duration) +nanoseconds+)) +nanoseconds+)
    (check-duration duration seconds nanoseconds)
    (time-message class seconds nanoseconds)))

;;; Struct, Value and ListValue.  Null is :NULL, true T and false NIL, a list a
;;; vector and a Struct a hash table, so none can be taken for another.

(defun held-number (message)
  "The number of the field that is set in MESSAGE, a Value, or NIL."
  (loop for number from 1 to 6
        when (field-bound-p message (find-field-numbered (class-of message) number))
          return number))

(defun value-lisp-value (message)
  "What MESSAGE, a Value, holds."
  (let ((number (held-number message)))
    (case number
      ((nil) (refuse-value message "a Value has to hold something"))
      (1 :null)
      ((5 6) (lisp-value (numbered-value message number)))
      (t (numbered-value message number)))))

(defun struct-lisp-value (message)
  "A hash table of what MESSAGE, a Struct, holds."
  (let ((table (make-map)))
    (loop for key being the hash-keys of (numbered-value message 1) using (hash-value value)
          do (setf (gethash key table) (lisp-value value)))
    table))

(defun value-message (class value)
  "The Value, of CLASS, for VALUE."
  (multiple-value-bind (number held)
      (typecase value
        ((eql :null) (values 1 :null-value))
        ((or real float-sentinel) (values 2 (checked-scalar :double value)))
        (string (values 3 value))
        (boolean (values 4 value))
        (hash-table (values 5 (struct-message (numbered-class class 5) value)))
        (vector (values 6 (list-message (numbered-class class 6) value)))
        (t (refuse-value value "a Value is made of :NULL, T, NIL, a real number, a string, a vector or a hash table")))
    (set-numbered-value (make-instance class) number held)))

(defun struct-message (class table)
  "The Struct, of CLASS, for TABLE."
  (unless (hash-table-p table)
    (refuse-value table "a Struct is made of a hash table"))
  (let ((fields (make-map))
        (value-class (numbered-class class 1)))
    (loop for key being the hash-keys of table using (hash-value value)
          do (unless (stringp key)
               (refuse-value key "the keys of a Struct are strings"))
             (setf (gethash key fields) (value-message value-class value)))
    (set-numbered-value (make-instance class) 1 fields)))

(defun list-message (class values)
  "The ListValue, of CLASS, for VALUES."
  (unless (and (vectorp values) (not (stringp values)))
    (refuse-value values "a ListValue is made of a vector"))
  (let ((value-class (numbered-class class 1)))
    (set-numbered-value (make-instance class) 1
                        (map 'vector (lambda (value) (value-message value-class value)) values))))

;;; Wrappers and field masks

(defun checked-scalar (type value)
  "VALUE as a field of the scalar TYPE reads it.  Signals INVALID-VALUE if it can't be
the value of one."
  (handler-case (scalar-default type value t)
    (encode-error (condition)
      (refuse-value value "~A" (encode-error-reason condition)))))

(defun wrapper-message (class value)
  "The wrapper, of CLASS, for VALUE."
  (set-numbered-value (make-instance class) 1
                      (checked-scalar (field-type (find-field-numbered class 1)) value)))

(defun mask-message (class paths)
  "The FieldMask, of CLASS, with PATHS."
  (unless (and (listp paths) (every #'stringp paths))
    (refuse-value paths "a FieldMask is made of a list of strings"))
  (set-numbered-value (make-instance class) 1 (coerce paths 'vector)))

;;; All of them

(defun lisp-value (message)
  "What MESSAGE, of one of Google's well-known types, means in Lisp:

  Timestamp           a universal time, and as a second value the nanoseconds
                      after it
  Duration            a rational number of seconds
  Struct              a hash table from strings to values
  ListValue           a vector of values
  Value               :NULL, T, NIL, a number, a string, or either of those two
  FieldMask           a list of its paths, which are strings
  a wrapper           the value it wraps

Signals INVALID-VALUE if MESSAGE doesn't hold a valid value of its type, and a
TYPE-ERROR if it is of another type."
  (case (well-known-kind (message-class-of message))
    (:timestamp (multiple-value-bind (seconds nanoseconds) (time-parts message #'check-timestamp)
                  (values (+ seconds +unix-epoch+) nanoseconds)))
    (:duration (multiple-value-bind (seconds nanoseconds) (time-parts message #'check-duration)
                 (+ seconds (/ nanoseconds +nanoseconds+))))
    (:struct (struct-lisp-value message))
    (:list-value (map 'vector #'lisp-value (numbered-value message 1)))
    (:value (value-lisp-value message))
    (:field-mask (coerce (numbered-value message 1) 'list))
    (:wrapper (numbered-value message 1))
    (t (error 'type-error :datum message
                          :expected-type '(or google.protobuf:timestamp google.protobuf:duration
                                           google.protobuf:struct google.protobuf:list-value
                                           google.protobuf:value google.protobuf:field-mask)))))

(defun wrap-value (class value &optional (nanoseconds 0))
  "The message of CLASS, one of Google's well-known types or its name, that means
VALUE: the reverse of LISP-VALUE.  NANOSECONDS, for a Timestamp, are those after
VALUE.  A Duration is made of any real number, and rounded to nanoseconds.  Signals
INVALID-VALUE if the type can't hold VALUE, and a TYPE-ERROR for another type."
  (let ((found (find-message-class class)))
    (case (well-known-kind found)
      (:timestamp (timestamp-message found value nanoseconds))
      (:duration (duration-message found value))
      (:struct (struct-message found value))
      (:list-value (list-message found value))
      (:value (value-message found value))
      (:field-mask (mask-message found value))
      (:wrapper (wrapper-message found value))
      (t (error 'type-error :datum class
                            :expected-type '(member google.protobuf:timestamp google.protobuf:duration
                                             google.protobuf:struct google.protobuf:list-value
                                             google.protobuf:value google.protobuf:field-mask))))))

;;; Any: a message of any type, as its encoding and the name of the type

(defun url-type-name (url)
  "The name of the type that URL, the type URL of an Any, ends in, or NIL if it is
none."
  (let ((slash (position #\/ url :from-end t)))
    (and slash (< (1+ slash) (length url)) (subseq url (1+ slash)))))

(defun any-type-name (any)
  "The full name of the type of the message in ANY, or NIL if ANY doesn't say."
  (url-type-name (numbered-value (check-any any) 1)))

(defun check-any (any)
  "Return ANY.  Signals a TYPE-ERROR if it isn't an Any."
  (unless (eq (well-known-kind (message-class-of any)) :any)
    (error 'type-error :datum any :expected-type 'google.protobuf:any))
  any)

(defun pack-any (message &key (url-prefix "type.googleapis.com"))
  "An Any that holds MESSAGE.  Its type URL is URL-PREFIX, a slash and the full name of
the type.  Signals INVALID-VALUE if the class of MESSAGE has no schema name, and
what ENCODE-MESSAGE does."
  (let ((name (class-schema-name (message-class-of message))))
    (unless name
      (refuse-value message "its class has no :SCHEMA-NAME"))
    (make-instance 'google.protobuf:any
                   :type-url (concatenate 'string url-prefix "/" name)
                   :value (encode-message message))))

(defun any-class (any)
  "The class of the message in ANY.  Signals UNKNOWN-TYPE if there is none."
  (let ((name (any-type-name any)))
    (or (and name (find-message-type name))
        (error 'unknown-type :name name))))

(defun unpack-any (any &rest options &key &allow-other-keys)
  "The message in ANY.  OPTIONS are those of DECODE-MESSAGE.  Signals UNKNOWN-TYPE if
no message class has the name of its type, and what DECODE-MESSAGE does."
  (apply #'decode-message (any-class any) (numbered-value any 2) options))
