;;;; src/decode-json.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; From JSON to messages, by Google's ProtoJSON format.  A value that the reader is
;;; asked to ignore, a name that an enum doesn't have, comes back as :UNKNOWN from
;;; the functions here, which no field holds.

(defun read-json-integer (reader type)
  "Read an integer of the scalar TYPE, which may be in quotes."
  (number-as reader type
             (if (next-char-p reader #\")
                 (quoted-number reader (read-json-string reader))
                 (read-json-number reader))))

(defun read-json-real (reader type)
  "Read a :FLOAT or a :DOUBLE, which may be in quotes."
  (if (next-char-p reader #\")
      (let* ((string (read-json-string reader))
             (special (assoc string '(("NaN" . :nan) ("Infinity" . :infinity)
                                      ("-Infinity" . :-infinity))
                             :test #'string=)))
        (finite-or-special reader type (if special (rest special) (quoted-number reader string)) special))
      (finite-or-special reader type (read-json-number reader) nil)))

(defun finite-or-special (reader type value special-p)
  "VALUE as a :FLOAT or :DOUBLE.  An infinity that wasn't written as one, SPECIAL-P,
is a number out of range."
  (number-as reader type (if (and (eq value :infinity) (not special-p)) (expt 10 400) value)))

(defun read-json-scalar (reader type)
  "Read a value of the scalar TYPE."
  (case type
    ((:float :double) (read-json-real reader type))
    (:bool (cond ((next-char-p reader #\t) (expect-word reader "true") t)
                 (t (expect-word reader "false") nil)))
    (:string (read-json-string reader))
    (:bytes (or (parse-base-64 (read-json-string reader))
                (fail-text reader "This string isn't in base 64")))
    (t (read-json-integer reader type))))

(defun null-enum-p (field)
  "True if the values of FIELD are of the enum NullValue, which JSON writes as null."
  (and (eq (resolve-field field) :enum)
       (equal (enum-schema-name (field-referent field)) "google.protobuf.NullValue")))

(defun read-json-enum (reader enum)
  "Read a value of ENUM: a name or a number.  Returns :UNKNOWN for one it doesn't have if
READER is to discard those."
  (let ((value
          (if (next-char-p reader #\")
              (let ((name (read-json-string reader)))
                (or (gethash name (enum-named enum))
                    (let ((number (and (eql (length name) (nth-value 1 (parse-json-number name 0 (length name))))
                                       (number-as reader :int32 (quoted-number reader name)))))
                      (and number (number-value enum number)))))
              (number-value enum (read-json-integer reader :int32)))))
    (cond (value)
          ((eq (reader-unknown-fields reader) :discard) :unknown)
          (t (fail-text reader "The enum ~S has no such value" (enum-name enum))))))

(defun read-json-null-p (reader)
  "Step over null and return true, if READER is at it."
  (when (next-char-p reader #\n)
    (expect-word reader "null")
    t))

(defun read-json-value (reader field)
  "Read one value of FIELD."
  (skip-blanks reader)
  (ecase (resolve-field field)
    (:scalar (read-json-scalar reader (field-type field)))
    (:message (read-json-message reader (field-referent field)))
    (:enum (if (and (null-enum-p field) (read-json-null-p reader))
               (enum-default (field-referent field))
               (read-json-enum reader (field-referent field))))))

(defun read-json-key (reader type name)
  "NAME, the name of a value in an object, as a key of the scalar TYPE."
  (case type
    (:string name)
    (:bool (cond ((string= name "true") t)
                 ((string= name "false") nil)
                 (t (fail-text reader "This key is neither \"true\" nor \"false\""))))
    (t (number-as reader type (quoted-number reader name)))))

(defun read-json-map (reader field)
  "Read the object that holds the map FIELD."
  (let ((table (make-map))
        (value-field (field-value-field field)))
    (read-json-object reader
                      (lambda (name)
                        (let ((key (read-json-key reader (field-key-type field) name)))
                          (when (nth-value 1 (gethash key table))
                            (fail-text reader "This key is here already"))
                          (let ((value (read-json-value reader value-field)))
                            (unless (eq value :unknown)
                              (setf (gethash key table) value))))))
    table))

(defun read-json-list (reader field)
  "Read the array that holds the repeated FIELD."
  (let ((values (make-values)))
    (read-json-array reader
                     (lambda ()
                       (let ((value (read-json-value reader field)))
                         (unless (eq value :unknown)
                           (vector-push-extend value values)))))
    values))

(defun json-field (class name)
  "The FIELD of CLASS that NAME stands for in JSON, or NIL: its name there, its name in
the schema, or that of an extension in brackets."
  (let ((layout (class-layout class))
        (end (1- (length name))))
    (if (and (plusp end) (char= (char name 0) #\[) (char= (char name end) #\]))
        (let ((field (gethash (subseq name 1 end) (layout-schema-names layout))))
          (and field (field-extension-p field) field))
        (values (gethash name (layout-json-names layout))))))

(defun read-json-field (reader message field seen)
  "Read the value of FIELD of MESSAGE.  Null leaves it unset, unless it can hold that."
  (cond ((and (next-char-p reader #\n)
              (not (and (member (field-label field) '(:optional :required))
                        (or (null-enum-p field)
                            (and (eq (resolve-field field) :message)
                                 (eq (well-known-kind (field-referent field)) :value))))))
         (expect-word reader "null"))
        (t
         (mark-seen reader seen field)
         (let ((value (ecase (field-label field)
                        ((:optional :required) (read-json-value reader field))
                        (:repeated (read-json-list reader field))
                        (:map (read-json-map reader field)))))
           (unless (eq value :unknown)
             (setf (field-value message field) value))))))

(defun read-json-member (reader message name seen)
  "Read the value that MESSAGE has for NAME in JSON.  SEEN has the fields that it has a
value for already."
  (let ((field (json-field (class-of message) name)))
    (cond (field
           (push (field-name field) (reader-path reader))
           (read-json-field reader message field seen)
           (pop (reader-path reader)))
          ((eq (reader-unknown-fields reader) :discard)
           (skip-json-value reader))
          (t (fail-text reader "There is no field ~S" name)))))

;;; Well-known types

(defun read-json-parts (reader class parse check)
  "Read a Timestamp or a Duration of CLASS from a string that PARSE takes apart and CHECK
looks at."
  (let ((string (read-json-string reader)))
    (multiple-value-bind (seconds nanoseconds) (funcall parse string)
      (unless seconds
        (fail-text reader "This isn't how a ~A is written"
                   (if (eq (well-known-kind class) :timestamp) "Timestamp" "Duration")))
      (handler-case (funcall check string seconds nanoseconds)
        (invalid-value (condition)
          (fail-text reader "This is out of range: ~A" (invalid-value-reason condition))))
      (time-message class seconds nanoseconds))))

(defun split-paths (string)
  "The parts of STRING between its commas, or none if it is empty."
  (if (string= string "")
      '()
      (loop with start = 0
            for end = (position #\, string :start start)
            collect (subseq string start end)
            while end
            do (setf start (1+ end)))))

(defun read-json-mask (reader class)
  "Read a FieldMask of CLASS."
  (set-numbered-value (make-instance class) 1
                      (map 'vector
                           (lambda (path)
                             (or (snake-path path)
                                 (fail-text reader "~S can't be a path of a FieldMask" path)))
                           (split-paths (read-json-string reader)))))

(defun read-json-any-value (reader class)
  "Read a Value of CLASS, which can be any value of JSON."
  (let ((number (case (next-char reader)
                  (#\n 1)
                  (#\" 3)
                  ((#\t #\f) 4)
                  (#\{ 5)
                  (#\[ 6)
                  (t 2))))
    (set-numbered-value (make-instance class) number
                        (if (= number 2)
                            (finite-or-special reader :double (read-json-number reader) nil)
                            (read-json-value reader (find-field-numbered class number))))))

(defun json-type-url (reader)
  "The value of @type in the object that READER is at, or NIL.  Second, true if the object
has anything in it.  Leaves READER where it was."
  (let ((start (reader-position reader)) (url nil) (members-p nil))
    ;; It nearly always comes first, and then nothing is read twice.
    (block search
      (read-json-object reader
                        (lambda (name)
                          (setf members-p t)
                          (cond ((string= name "@type")
                                 (setf url (read-json-string reader))
                                 (ascend reader)
                                 (return-from search))
                                (t (skip-json-value reader))))))
    (setf (reader-position reader) start)
    (values url members-p)))

(defun read-json-packed (reader class)
  "Read the message in an Any from the object that READER is at.  CLASS is that of the
message."
  (let ((kind (json-kind class)) (message nil) (seen (make-hash-table :test 'eq)) (type-p nil))
    (unless kind
      (setf message (make-instance class)))
    (read-json-object reader
                      (lambda (name)
                        (cond ((string= name "@type")
                               (when type-p
                                 (fail-text reader "This object has a second \"@type\""))
                               (setf type-p t)
                               (read-json-string reader))
                              ((null kind) (read-json-member reader message name seen))
                              ((and (string= name "value") (null message))
                               (setf message (read-json-message reader class)))
                              (t (fail-text reader "This Any has only \"@type\" and one \"value\"")))))
    (or message (fail-text reader "This Any has no \"value\""))))

(defun read-json-any (reader class)
  "Read an Any of CLASS."
  (multiple-value-bind (url members-p) (json-type-url reader)
    (let* ((name (and url (url-type-name url)))
           (packed-class (and name (find-message-type name)))
           (any (make-instance class)))
      (cond (packed-class
             (let ((message (read-json-packed reader packed-class)))
               (set-numbered-value any 1 url)
               (set-numbered-value any 2 (encode-message message :check-required nil
                                                                 ;; A Struct nests three deep
                                                                 ;; for each object.
                                                                 :max-depth (* 4 (1+ (reader-max-depth reader)))))))
            (url (fail-text reader "There is no message class for the type URL ~S" url))
            (members-p (fail-text reader "This Any has no \"@type\""))
            (t (read-json-object reader #'identity)
               any)))))

(defun json-kind (class)
  "What the message class CLASS is among the well-known types that JSON writes in a form
of their own, or NIL."
  (let ((kind (well-known-kind class)))
    (if (eq kind :empty) nil kind)))

(defun read-json-message (reader class)
  "Read a message of CLASS."
  (ecase (json-kind class)
    ((nil) (let ((message (make-instance class))
                 (seen (make-hash-table :test 'eq)))
             (read-json-object reader (lambda (name) (read-json-member reader message name seen)))
             message))
    (:any (read-json-any reader class))
    (:value (read-json-any-value reader class))
    (:struct (set-numbered-value (make-instance class) 1
                                 (read-json-map reader (find-field-numbered class 1))))
    (:list-value (set-numbered-value (make-instance class) 1
                                     (read-json-list reader (find-field-numbered class 1))))
    (:wrapper (set-numbered-value (make-instance class) 1
                                  (read-json-value reader (find-field-numbered class 1))))
    (:timestamp (read-json-parts reader class #'parse-timestamp #'check-timestamp))
    (:duration (read-json-parts reader class #'parse-duration #'check-duration))
    (:field-mask (read-json-mask reader class))))

(defun decode-json (class json &key (max-size +default-max-size+) (max-depth +default-max-depth+)
                                    (unknown-fields :error) (check-required t))
  "The message of CLASS, a message class or its name, that JSON, a string or its octets in
UTF-8, stands for in Google's ProtoJSON format.  Signals a DECODE-ERROR if it stands for
none.

MAX-SIZE is the most characters or octets to read, or NIL for no limit, and MAX-DEPTH how
deeply arrays and objects may nest.  UNKNOWN-FIELDS says what to do with fields that the
class doesn't have, and with names that an enum doesn't have: signal an :ERROR or :DISCARD
them.  Unless CHECK-REQUIRED is NIL, a missing required field is an error."
  (let ((class (find-message-class class))
        (reader (make-text-reader json :max-size max-size :max-depth max-depth
                                       :unknown-fields unknown-fields)))
    (skip-blanks reader)
    (let ((message (read-json-message reader class)))
      (expect-json-end reader)
      (when check-required
        (check-required reader message))
      message)))
