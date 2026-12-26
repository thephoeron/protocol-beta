;;;; src/conditions.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; Every condition the library signals on purpose inherits from
;;; PROTOCOL-BETA-ERROR.  Decoding conditions carry the position of the octet
;;; where the trouble was found and the path of fields that led to it.

(define-condition protocol-beta-error (error)
  ()
  (:documentation "The superclass of every error PROTOCOL-BETA signals."))

;;; Decoding

(defun write-path (path stream)
  "Write PATH, a list of field names, to STREAM as \" in field a.b\"."
  (when path
    (format stream " in field ~(~{~A~^.~}~)" path)))

(define-condition decode-error (protocol-beta-error)
  ((position :initarg :position :reader decode-error-position
             :documentation "The index of the octet, or the character, where the trouble was
found, or NIL if that isn't known.")
   (line :initarg :line :initform nil :reader decode-error-line
         :documentation "The line of the text where the trouble was found, or NIL.")
   (column :initarg :column :initform nil :reader decode-error-column
           :documentation "The column of the text, from 1, or NIL.")
   (path :initarg :path :initform '() :reader decode-error-path
         :documentation "The names of the fields being read, outermost first."))
  (:documentation "Octets, or a text, that are not a valid encoding of the message asked for.")
  ;; Clasp looks up a function named here before the file has defined it.
  (:report (lambda (condition stream) (report-decode-error condition stream))))

(defgeneric describe-decode-error (condition stream)
  (:documentation "Write what is wrong with the input to STREAM, without its position."))

(defmethod describe-decode-error ((condition decode-error) stream)
  "Say only that the input is invalid."
  (write-string "Invalid input" stream))

(defun report-decode-error (condition stream)
  "Write to STREAM what is wrong, where, and in which field."
  (describe-decode-error condition stream)
  (cond ((decode-error-line condition)
         (format stream " at line ~D, column ~D" (decode-error-line condition)
                 (decode-error-column condition)))
        ((decode-error-position condition)
         (format stream " at octet ~D" (decode-error-position condition))))
  (write-path (decode-error-path condition) stream)
  (write-char #\. stream))

(define-condition truncated-input (decode-error)
  ()
  (:documentation "The input, or the message it is part of, ends inside a value."))

(defmethod describe-decode-error ((condition truncated-input) stream)
  "Say that the input ends too early."
  (write-string "The input ends inside a value" stream))

(define-condition invalid-varint (decode-error)
  ()
  (:documentation "A variable-length integer of more than 64 bits or ten octets."))

(defmethod describe-decode-error ((condition invalid-varint) stream)
  "Say that a varint is too long."
  (write-string "A variable-length integer has more than 64 bits" stream))

(define-condition invalid-tag (decode-error)
  ()
  (:documentation "A field tag with field number 0, a number too large, an unknown wire type,
or a group end that matches no group start."))

(defmethod describe-decode-error ((condition invalid-tag) stream)
  "Say that a tag is invalid."
  (write-string "Invalid field tag" stream))

(define-condition invalid-utf-8 (decode-error)
  ()
  (:documentation "A string field whose octets are not valid UTF-8."))

(defmethod describe-decode-error ((condition invalid-utf-8) stream)
  "Say that a string isn't UTF-8."
  (write-string "A string is not valid UTF-8" stream))

(define-condition unsupported-character (decode-error)
  ()
  (:documentation "A string with a character above U+FFFF, on a Lisp that has none."))

(defmethod describe-decode-error ((condition unsupported-character) stream)
  "Say that this Lisp can't hold a string."
  (write-string "This Lisp has no characters above U+FFFF, and there is one" stream))

(define-condition limit-exceeded (decode-error)
  ((kind :initarg :kind :reader limit-exceeded-kind
         :documentation "Which limit: :SIZE or :DEPTH.")
   (limit :initarg :limit :reader limit-exceeded-limit
          :documentation "The limit that was in force."))
  (:documentation "The input is larger or more deeply nested than the caller allows."))

(defmethod describe-decode-error ((condition limit-exceeded) stream)
  "Name the limit that was exceeded."
  (format stream "The input exceeds the ~(~A~) limit of ~D"
          (limit-exceeded-kind condition) (limit-exceeded-limit condition)))

(define-condition unknown-field (decode-error)
  ((number :initarg :number :reader unknown-field-number
           :documentation "The number of the field."))
  (:documentation "A field that the message's class doesn't have, or a closed enum's value that
the enum doesn't have, where the caller asked for these to be errors."))

(defmethod describe-decode-error ((condition unknown-field) stream)
  "Say which field is unknown."
  (format stream "Field number ~D is unknown, or has an unknown value,"
          (unknown-field-number condition)))

(define-condition missing-field (decode-error)
  ((name :initarg :name :reader missing-field-name
         :documentation "The name of the field."))
  (:documentation "A message without one of its required fields."))

(defmethod describe-decode-error ((condition missing-field) stream)
  "Say which field is missing."
  (format stream "The required field ~(~A~) is missing" (missing-field-name condition)))

(define-condition invalid-text (decode-error)
  ((reason :initarg :reason :reader invalid-text-reason
           :documentation "What is wrong, as a sentence without its full stop."))
  (:documentation "JSON or a text that isn't well-formed, or that doesn't fit the message asked for."))

(defmethod describe-decode-error ((condition invalid-text) stream)
  "Give the reason."
  (write-string (invalid-text-reason condition) stream))

;;; Encoding

(define-condition encode-error (protocol-beta-error)
  ((value :initarg :value :initform nil :reader encode-error-value
          :documentation "The value that can't be encoded.")
   (path :initarg :path :initform '() :reader encode-error-path
         :documentation "The names of the fields being written, outermost first.")
   (reason :initarg :reason :initform "the value can't be encoded"
           :reader encode-error-reason
           :documentation "What is wrong, as a phrase."))
  (:documentation "A message that has no valid encoding.")
  (:report (lambda (condition stream)
             (let ((*print-length* 8)
                   (*print-level* 2)
                   (*print-circle* nil))
               (format stream "Can't encode ~S" (encode-error-value condition)))
             (write-path (encode-error-path condition) stream)
             (format stream ": ~A." (encode-error-reason condition)))))

;;; Well-known types

(define-condition invalid-value (protocol-beta-error)
  ((value :initarg :value :reader invalid-value-value
          :documentation "The value, or the message that holds it.")
   (reason :initarg :reason :reader invalid-value-reason
           :documentation "What is wrong, as a phrase."))
  (:documentation "A value that a well-known type can't hold, or a message of one that holds no
valid value.")
  (:report (lambda (condition stream)
             (let ((*print-length* 8)
                   (*print-level* 2)
                   (*print-circle* nil))
               (format stream "~S is not valid: ~A." (invalid-value-value condition)
                       (invalid-value-reason condition))))))

(define-condition unknown-type (protocol-beta-error)
  ((name :initarg :name :reader unknown-type-name
         :documentation "The full name of the type, or NIL if there wasn't one."))
  (:documentation "An Any that holds a message of a type for which there is no class.")
  (:report (lambda (condition stream)
             (format stream "There is no message class for the type ~S."
                     (unknown-type-name condition)))))

;;; Definitions

(define-condition invalid-field-definition (protocol-beta-error)
  ((class-name :initarg :class-name :reader invalid-field-definition-class-name
               :documentation "The name of the message class or enum, or NIL if it isn't known.")
   (slot-name :initarg :slot-name :initform nil
              :reader invalid-field-definition-slot-name
              :documentation "The name of the slot, or NIL if the class is at fault.")
   (reason :initarg :reason :reader invalid-field-definition-reason
           :documentation "What is wrong, as a phrase."))
  (:documentation "A message class, an extension or an enum whose definition isn't valid.")
  (:report (lambda (condition stream)
             (let ((class-name (invalid-field-definition-class-name condition))
                   (slot-name (invalid-field-definition-slot-name condition)))
               (if class-name
                   (format stream "The definition of ~S~@[, field ~S~]" class-name slot-name)
                   (format stream "The field ~S" slot-name)))
             (format stream ": ~A." (invalid-field-definition-reason condition)))))
