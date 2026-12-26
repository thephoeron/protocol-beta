;;;; src/encode-json.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; From messages to JSON, by Google's ProtoJSON format.  Fields come in order of
;;; number and the keys of maps sorted, so the same message gives the same text on
;;; every Lisp.

(defstruct (json-writer (:include message-writer) (:conc-name writer-) (:copier nil) (:predicate nil)
                        (:constructor make-json-writer
                            (stream max-depth depth-left check-required-p defaults-p
                             numeric-enums-p schema-names-p)))
  "A stream of characters and the options of ENCODE-JSON."
  (stream nil :type stream :read-only t)
  (check-required-p t :read-only t)
  (defaults-p nil :read-only t)
  (numeric-enums-p nil :read-only t)
  (schema-names-p nil :read-only t))

(defun write-json-string (writer string)
  "Write STRING in quotes.  Signals an ENCODE-ERROR if it holds half of a surrogate
pair."
  (unless (whole-surrogates-p string)
    (fail-writing writer string "a string holds half of a surrogate pair"))
  (let ((stream (writer-stream writer)))
    (write-char #\" stream)
    (loop for index from 0 below (length string)
          for char = (char string index)
          for code = (char-code char)
          do (cond ((<= #xD800 code #xDBFF)
                    ;; Where one character can stand for the pair, it does.
                    (incf index)
                    (write-code (+ #x10000 (ash (- code #xD800) 10)
                                   (- (char-code (char string index)) #xDC00))
                                stream))
                   ((or (char= char #\") (char= char #\\))
                    (write-char #\\ stream)
                    (write-char char stream))
                   ((or (< code 32) (= code 127)) (format stream "\\u~(~4,'0x~)" code))
                   (t (write-char char stream))))
    (write-char #\" stream)))

(defun write-json-real (writer value type)
  "Write VALUE, a :FLOAT or a :DOUBLE."
  (let* ((format (if (eq type :float) *single-format* *double-format*))
         (bits (real-bits writer value type))
         (stream (writer-stream writer)))
    (ecase (classify-bits format bits)
      (:finite (write-float-bits format bits stream))
      (:infinity (write-string "\"Infinity\"" stream))
      (:-infinity (write-string "\"-Infinity\"" stream))
      (:nan (write-string "\"NaN\"" stream)))))

(defun write-json-text (writer value)
  "Write VALUE, a string.  One that isn't UTF-8, and so is kept as octets, has no
JSON."
  (unless (stringp value)
    (fail-value writer value "a string, because JSON is UTF-8"))
  (write-json-string writer value))

(defun write-json-scalar (writer value type)
  "Write VALUE, which has the scalar TYPE."
  (let ((stream (writer-stream writer)))
    (case type
      (:bool
       (check-boolean writer value)
       (write-string (if value "true" "false") stream))
      ((:float :double) (write-json-real writer value type))
      (:string (write-json-text writer value))
      (:bytes
       (check-octets writer value)
       (write-char #\" stream)
       (write-base-64 value stream)
       (write-char #\" stream))
      (t
       (check-integer writer value type)
       ;; JavaScript can't hold every integer of 64 bits.
       (format stream (if (member type '(:int64 :uint64 :sint64 :fixed64 :sfixed64)) "\"~D\"" "~D")
               value)))))

(defun write-json-enum (writer value field)
  "Write VALUE, one of the enum of FIELD."
  (let* ((enum (field-referent field))
         (number (checked-enum-number writer value field))
         (keyword (if (keywordp value) value (gethash number (enum-keywords enum))))
         (stream (writer-stream writer)))
    (cond ((null-enum-p field) (write-string "null" stream))
          ((and keyword (not (writer-numeric-enums-p writer)))
           (write-json-string writer (gethash keyword (enum-names enum))))
          (t (format stream "~D" number)))))

(defun write-json-value (writer value field)
  "Write VALUE, one value of FIELD."
  (ecase (resolve-field field)
    (:scalar (write-json-scalar writer value (field-type field)))
    (:enum (write-json-enum writer value field))
    (:message
     (check-submessage writer value field)
     (write-json-message writer value))))

(defun write-json-items (writer open close items function)
  "Write the characters OPEN and CLOSE, and between them what FUNCTION writes for each
of ITEMS, a sequence, with commas."
  (let ((stream (writer-stream writer)) (first-p t))
    (write-char open stream)
    (call-nested writer (lambda (writer)
                          (declare (ignore writer))
                          (map nil (lambda (item)
                                     (if first-p
                                         (setf first-p nil)
                                         (write-char #\, stream))
                                     (funcall function item))
                               items)))
    (write-char close stream)))

(defun write-json-list (writer values field)
  "Write VALUES, all that the repeated FIELD has."
  (check-values writer values)
  (write-json-items writer #\[ #\] values (lambda (value) (write-json-value writer value field))))

(defun write-json-key (writer key type)
  "Write KEY, of the scalar TYPE, as the name of a value in an object."
  (let ((stream (writer-stream writer)))
    (case type
      (:string (write-json-text writer key))
      (:bool
       (check-boolean writer key)
       (write-string (if key "\"true\"" "\"false\"") stream))
      (t
       (check-integer writer key type)
       (format stream "\"~D\"" key)))
    (write-char #\: stream)))

(defun write-json-map (writer table field)
  "Write TABLE, a hash table, as the map FIELD."
  (write-json-items writer #\{ #\} (sorted-keys writer table)
                    (lambda (key)
                      (write-json-key writer key (field-key-type field))
                      (write-json-value writer (gethash key table) (field-value-field field)))))

(defun write-json-name (writer field)
  "Write the name of FIELD, with its colon."
  (write-json-string writer
                     (cond ((field-extension-p field)
                            (concatenate 'string "[" (field-schema-name field) "]"))
                           ((writer-schema-names-p writer) (field-schema-name field))
                           (t (field-json-name field))))
  (write-char #\: (writer-stream writer)))

(defun write-json-field (writer value field)
  "Write VALUE, all that a message has for FIELD, with its name."
  (write-json-name writer field)
  (ecase (field-label field)
    ((:optional :required) (write-json-value writer value field))
    (:repeated (write-json-list writer value field))
    (:map (write-json-map writer value field))))

(defun default-written-p (writer message field)
  "True if FIELD, which isn't set in MESSAGE, is written with its default all the same:
one that can't tell whether it is set."
  (and (writer-defaults-p writer)
       (not (field-extension-p field))
       (or (member (field-label field) '(:repeated :map))
           (and (field-implicit-p field) (not (eq (resolve-field field) :message))))
       (not (set-p message field))))

(defun json-members (writer message)
  "The fields of MESSAGE to write, each a list of a value and the FIELD, in order."
  (let ((members '()))
    (map-set-fields (lambda (value field) (push (list value field) members))
                    writer message (writer-check-required-p writer))
    (when (writer-defaults-p writer)
      (loop for field across (layout-fields (class-layout (class-of message)))
            do (when (default-written-p writer message field)
                 (push (list (field-value message field) field) members))))
    (sort members #'< :key (lambda (member) (field-number (second member))))))

(defun write-json-members (writer message first-p)
  "Write the fields of MESSAGE.  Unless FIRST-P, there is something before them."
  (dolist (member (json-members writer message))
    (destructuring-bind (value field) member
      (if first-p
          (setf first-p nil)
          (write-char #\, (writer-stream writer)))
      (push (field-name field) (writer-path writer))
      (write-json-field writer value field)
      (pop (writer-path writer)))))

;;; Well-known types

(defun call-with-valid-value (writer message function)
  "Call FUNCTION.  An INVALID-VALUE from it is an ENCODE-ERROR about MESSAGE."
  (handler-case (funcall function)
    (invalid-value (condition)
      (fail-writing writer message (invalid-value-reason condition)))))

(defun write-json-quoted (writer function)
  "Write what FUNCTION writes to a stream, in quotes."
  (let ((stream (writer-stream writer)))
    (write-char #\" stream)
    (funcall function stream)
    (write-char #\" stream)))

(defun write-json-parts (writer message check write)
  "Write MESSAGE, a Timestamp or a Duration that CHECK looks at, as WRITE does its parts."
  (multiple-value-bind (seconds nanoseconds)
      (call-with-valid-value writer message (lambda () (time-parts message check)))
    (write-json-quoted writer (lambda (stream) (funcall write seconds nanoseconds stream)))))

(defun write-json-mask (writer message)
  "Write MESSAGE, a FieldMask."
  (let ((paths (map 'list (lambda (path)
                            (or (camel-path path)
                                (fail-writing writer path "JSON can't show this path of a FieldMask")))
                    (numbered-value message 1))))
    (write-json-quoted writer (lambda (stream) (format stream "~{~A~^,~}" paths)))))

(defun write-json-any-value (writer message)
  "Write MESSAGE, a Value."
  (let* ((number (held-number message))
         (value (and number (numbered-value message number))))
    (cond ((null number) (fail-writing writer message "a Value has to hold something"))
          ((= number 1) (write-string "null" (writer-stream writer)))
          ((and (= number 2)
                (not (eq (classify-bits *double-format* (real-bits writer value :double)) :finite)))
           (fail-writing writer value "a Value can't show an infinity or a NaN in JSON"))
          (t (write-json-value writer value (find-field-numbered (class-of message) number))))))

(defun write-json-packed (writer message)
  "Write the message in MESSAGE, an Any, with its type."
  (let ((packed (handler-case (unpack-any message :max-size nil :check-required nil
                                                  :max-depth (writer-depth-left writer))
                  ((or unknown-type decode-error) (condition)
                    (fail-writing writer message
                                  (format nil "it can't be unpacked: ~A"
                                          (string-right-trim "." (princ-to-string condition)))))))
        (stream (writer-stream writer)))
    (write-string "{\"@type\":" stream)
    (write-json-text writer (numbered-value message 1))
    (cond ((json-kind (class-of packed))
           (write-string ",\"value\":" stream)
           (write-json-message writer packed))
          (t (write-json-members writer packed nil)))
    (write-char #\} stream)))

(defun write-json-any (writer message)
  "Write MESSAGE, an Any."
  (if (and (equalp (numbered-value message 1) "") (zerop (length (numbered-value message 2))))
      (write-string "{}" (writer-stream writer))
      (call-nested writer (lambda (writer) (write-json-packed writer message)))))

(defun write-json-message (writer message)
  "Write MESSAGE."
  (let ((class (class-of message)))
    (flet ((only-field () (find-field-numbered class 1)))
      (ecase (json-kind class)
        ((nil)
         (write-char #\{ (writer-stream writer))
         (call-nested writer (lambda (writer) (write-json-members writer message t)))
         (write-char #\} (writer-stream writer)))
        (:any (write-json-any writer message))
        (:value (write-json-any-value writer message))
        (:struct (write-json-map writer (numbered-value message 1) (only-field)))
        (:list-value (write-json-list writer (numbered-value message 1) (only-field)))
        (:wrapper (write-json-value writer (numbered-value message 1) (only-field)))
        (:timestamp (write-json-parts writer message #'check-timestamp #'write-timestamp))
        (:duration (write-json-parts writer message #'check-duration #'write-duration))
        (:field-mask (write-json-mask writer message))))))

(defun encode-json (message &key (max-depth +default-max-depth+) (check-required t)
                                 defaults numeric-enums schema-names)
  "MESSAGE as a string of JSON in Google's ProtoJSON format.  Signals an ENCODE-ERROR if
it holds what its fields can't or JSON has no way to show, messages nested deeper than
MAX-DEPTH, or, unless CHECK-REQUIRED is NIL, lacks a required field.  Unknown fields are
left out.

With DEFAULTS, fields that can't tell whether they are set are written even if they are
zero or empty.  With NUMERIC-ENUMS, enums are written as numbers, and with SCHEMA-NAMES,
fields have the names of the schema instead of those in lowerCamelCase."
  (check-type max-depth (integer 0))
  (message-class-of message)
  (with-output-to-string (stream)
    (let ((*print-base* 10) (*print-radix* nil))
      (write-json-message (make-json-writer stream max-depth max-depth check-required defaults
                                            numeric-enums schema-names)
                          message))))
