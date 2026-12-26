;;;; src/decode-json.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; From JSON, as PARSE-JSON returns it, to messages, by Google's ProtoJSON format.  A
;;; value that the reader is asked to ignore, a name that an enum doesn't have, comes
;;; back as :UNKNOWN from the functions here, which no field holds.

(defun json-real (reader value type)
  "VALUE as a :FLOAT or a :DOUBLE, which may be in quotes."
  (let ((special (and (stringp value)
                      (assoc value '(("NaN" . :nan) ("Infinity" . :infinity)
                                     ("-Infinity" . :-infinity))
                             :test #'string=))))
    (number-as reader type (if special (rest special) (json-number reader value)))))

(defun json-scalar (reader value type)
  "VALUE as the scalar TYPE."
  (case type
    ((:float :double) (json-real reader value type))
    (:bool (eq (expect-json reader value '(member :true :false) "true or false") :true))
    (:string (json-string reader value))
    (:bytes (or (parse-base-64 (json-string reader value))
                (fail-text reader "This string isn't in base 64")))
    (t (number-as reader type (json-number reader value)))))

(defun null-enum-p (field)
  "True if the values of FIELD are of the enum NullValue, which JSON writes as null."
  (and (eq (resolve-field field) :enum)
       (equal (enum-schema-name (field-referent field)) "google.protobuf.NullValue")))

(defun json-enum (reader value enum)
  "VALUE, a name or a number, as a value of ENUM.  Returns :UNKNOWN for one it doesn't have
if READER is to discard those."
  (let* ((name (and (stringp value)
                    (or (gethash (json-string reader value) (enum-named enum))
                        (gethash value (enum-json-named enum)))))
         (number (cond (name nil)
                       ((stringp value) (number-in value))
                       (t (expect-json reader value 'rational "a name or a number")))))
    (cond (name)
          ((and number (number-value enum (number-as reader :int32 number))))
          ((eq (reader-unknown-fields reader) :discard) :unknown)
          (t (fail-text reader "The enum ~S has no such value" (enum-name enum))))))

(defun json-field-value (reader value field)
  "VALUE as one value of FIELD."
  (ecase (resolve-field field)
    (:scalar (json-scalar reader value (field-type field)))
    (:message (json-message reader value (field-referent field)))
    (:enum (if (and (null-enum-p field) (eq value :null))
               (enum-default (field-referent field))
               (json-enum reader value (field-referent field))))))

(defun json-key (reader type name)
  "NAME, the name of a value in an object, as a key of the scalar TYPE."
  (case type
    (:string (json-string reader name))
    (:bool (cond ((string= name "true") t)
                 ((string= name "false") nil)
                 (t (fail-text reader "This key is neither \"true\" nor \"false\""))))
    (t (number-as reader type (json-number reader name)))))

(defun json-map (reader object field)
  "OBJECT as the map FIELD."
  (let ((table (make-map))
        (value-field (field-value-field field)))
    (loop for (name . value) in (expect-json reader object 'list "an object")
          do (let ((key (json-key reader (field-key-type field) name))
                   (value (json-field-value reader value value-field)))
               (when (nth-value 1 (gethash key table))
                 (fail-text reader "The key ~S comes twice" name))
               (unless (eq value :unknown)
                 (setf (gethash key table) value))))
    table))

(defun json-list (reader array field)
  "ARRAY as the repeated FIELD."
  (let ((values (make-values)))
    (loop for element across (expect-json reader array '(and vector (not string)) "an array")
          do (let ((value (json-field-value reader element field)))
               (unless (eq value :unknown)
                 (vector-push-extend value values))))
    values))

(defun json-field (class name)
  "The FIELD of CLASS that NAME stands for in JSON, or NIL: its name there, its name in
the schema, or that of an extension in brackets."
  (let ((layout (class-layout class))
        (end (1- (length name))))
    (if (and (plusp end) (char= (char name 0) #\[) (char= (char name end) #\]))
        (values (gethash (subseq name 1 end) (layout-extension-names layout)))
        (values (gethash name (layout-json-names layout))))))

(defun holds-null-p (field)
  "True if null is a value of FIELD, and doesn't leave it unset."
  (and (member (field-label field) '(:optional :required))
       (or (null-enum-p field)
           (and (eq (resolve-field field) :message)
                (eq (well-known-kind (field-referent field)) :value)))))

(defun set-json-field (reader message field value seen)
  "Set FIELD of MESSAGE to what VALUE stands for."
  (unless (and (eq value :null) (not (holds-null-p field)))
    (mark-seen reader seen field)
    (let ((value (ecase (field-label field)
                   ((:optional :required) (json-field-value reader value field))
                   (:repeated (json-list reader value field))
                   (:map (json-map reader value field)))))
      (unless (eq value :unknown)
        (setf (field-value message field) value)))))

(defun set-json-member (reader message name value seen)
  "Set the field of MESSAGE that NAME stands for in JSON to what VALUE does.  SEEN has the
fields that have been set already."
  (let ((field (json-field (class-of message) (json-string reader name))))
    (cond (field
           (push (field-name field) (reader-path reader))
           (set-json-field reader message field value seen)
           (pop (reader-path reader)))
          ((not (eq (reader-unknown-fields reader) :discard))
           (fail-text reader "There is no field ~S" name)))))

;;; Well-known types

(defun json-parts (reader value class parse check)
  "VALUE as a Timestamp or a Duration of CLASS, which PARSE takes apart and CHECK looks at."
  (let ((string (json-string reader value)))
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
  (if (string= string "") '() (split-at #\, string)))

(defun json-mask (reader value class)
  "VALUE as a FieldMask of CLASS."
  (set-numbered-value (make-instance class) 1
                      (map 'vector
                           (lambda (path)
                             (or (snake-path path)
                                 (fail-text reader "~S can't be a path of a FieldMask" path)))
                           (split-paths (json-string reader value)))))

(defun json-any-value (reader value class)
  "VALUE, which can be of any kind, as a Value of CLASS."
  (let ((number (typecase value
                  ((eql :null) 1)
                  (rational 2)
                  (string 3)
                  ((member :true :false) 4)
                  (list 5)
                  (t 6))))
    (set-numbered-value (make-instance class) number
                        (json-field-value reader value (find-field-numbered class number)))))

(defun json-packed (reader members class)
  "The message of CLASS that MEMBERS, those of an Any but for its type, stand for."
  (cond ((null (json-kind class)) (json-message reader members class))
        ((null members) (fail-text reader "This Any has no \"value\""))
        ((or (rest members) (string/= (car (first members)) "value"))
         (fail-text reader "This Any has only \"@type\" and one \"value\""))
        (t (json-message reader (cdr (first members)) class))))

(defun json-any (reader value class)
  "VALUE as an Any of CLASS."
  (flet ((type-p (member) (string= (car member) "@type")))
    (let* ((members (expect-json reader value 'list "an object"))
           (types (remove-if-not #'type-p members))
           (any (make-instance class)))
      (cond ((null members) any)
            ((null types) (fail-text reader "This Any has no \"@type\""))
            ((rest types) (fail-text reader "This object has a second \"@type\""))
            (t (let* ((url (json-string reader (cdr (first types))))
                      (name (url-type-name url))
                      (packed-class (and name (find-message-type name))))
                 (unless packed-class
                   (fail-text reader "There is no message class for the type URL ~S" url))
                 (let ((message (json-packed reader (remove-if #'type-p members) packed-class)))
                   (set-numbered-value any 1 url)
                   (set-numbered-value any 2 (packed-octets reader message)))))))))

(defun json-kind (class)
  "What the message class CLASS is among the well-known types that JSON writes in a form
of their own, or NIL."
  (let ((kind (well-known-kind class)))
    (if (eq kind :empty) nil kind)))

(defun json-message (reader value class)
  "VALUE as a message of CLASS."
  (flet ((holding (function)
           (set-numbered-value (make-instance class) 1
                               (funcall function reader value (find-field-numbered class 1)))))
    (ecase (json-kind class)
      ((nil) (let ((message (make-instance class))
                   (seen (make-hash-table :test 'eq)))
               (loop for (name . value) in (expect-json reader value 'list "an object")
                     do (set-json-member reader message name value seen))
               message))
      (:any (json-any reader value class))
      (:value (json-any-value reader value class))
      (:struct (holding #'json-map))
      (:list-value (holding #'json-list))
      (:wrapper (holding #'json-field-value))
      (:timestamp (json-parts reader value class #'parse-timestamp #'check-timestamp))
      (:duration (json-parts reader value class #'parse-duration #'check-duration))
      (:field-mask (json-mask reader value class)))))

(defun decode-json (class json &key (max-size +default-max-size+) (max-depth +default-max-depth+)
                                    (unknown-fields :error) (check-required t))
  "The message of CLASS, a message class or its name, that JSON, a string or its octets in
UTF-8, stands for in Google's ProtoJSON format.  Signals a DECODE-ERROR if it stands for
none.

MAX-SIZE is the most characters or octets to read, or NIL for no limit, and MAX-DEPTH how
deeply arrays and objects may nest.  UNKNOWN-FIELDS says what to do with fields that the
class doesn't have, and with names that an enum doesn't have: signal an :ERROR or :DISCARD
them.  Unless CHECK-REQUIRED is NIL, a missing required field is an error."
  (let* ((class (find-message-class class))
         (value (parse-json (make-text-reader json :max-size max-size :max-depth max-depth
                                                  :unknown-fields unknown-fields)))
         (reader (make-json-reader max-depth unknown-fields check-required))
         (message (json-message reader value class)))
    (when check-required
      (check-required reader message))
    message))
