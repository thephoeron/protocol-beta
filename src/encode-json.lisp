;;;; src/encode-json.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; From messages to JSON, by Google's ProtoJSON format.  A message is first made into
;;; what shasht can write: strings, integers, vectors for arrays, lists that start with
;;; :OBJECT and go on with pairs, and the keywords :TRUE, :FALSE and :NULL.  Fields come
;;; in order of number and the keys of maps sorted, so the same message gives the same
;;; text on every Lisp.

(defstruct (json-writer (:include text-writer) (:conc-name writer-) (:copier nil) (:predicate nil)
                        (:constructor make-json-writer
                            (max-depth depth-left check-required-p defaults-p numeric-enums-p
                             schema-names-p)))
  "The options of ENCODE-JSON."
  (defaults-p nil :read-only t)
  (numeric-enums-p nil :read-only t)
  (schema-names-p nil :read-only t))

(defstruct (float-text (:copier nil) (:predicate nil) (:constructor make-float-text (digits)))
  "The digits of a float.  shasht doesn't write them so that every Lisp reads the same float
back."
  (digits "" :type string :read-only t))

(defmethod shasht:print-json-value ((value float-text) stream)
  "Write the digits as they are."
  (write-string (float-text-digits value) stream)
  value)

(defun json-real-form (writer value type)
  "What stands for VALUE, a :FLOAT or a :DOUBLE."
  (let* ((format (if (eq type :float) *single-format* *double-format*))
         (bits (real-bits writer value type)))
    (ecase (classify-bits format bits)
      (:finite (make-float-text (with-output-to-string (stream)
                                    (write-float-bits format bits stream))))
      (:infinity "Infinity")
      (:-infinity "-Infinity")
      (:nan "NaN"))))

(defun json-text-form (writer value)
  "What stands for VALUE, a string.  One that isn't UTF-8, and so is kept as octets, has no
JSON, and neither has one with half of a surrogate pair."
  (unless (stringp value)
    (fail-value writer value "a string, because JSON is UTF-8"))
  (when (find-if #'surrogate-p value)
    (fail-writing writer value "a string holds half of a surrogate pair"))
  value)

(defun json-boolean-form (writer value)
  "What stands for VALUE, a boolean."
  (check-boolean writer value)
  (if value :true :false))

(defun json-scalar-form (writer value type)
  "What stands for VALUE, which has the scalar TYPE."
  (case type
    (:bool (json-boolean-form writer value))
    ((:float :double) (json-real-form writer value type))
    (:string (json-text-form writer value))
    (:bytes
     (check-octets writer value)
     (base-64-text value))
    (t
     (check-integer writer value type)
     ;; JavaScript can't hold every integer of 64 bits.
     (if (member type '(:int64 :uint64 :sint64 :fixed64 :sfixed64))
         (format nil "~D" value)
         value))))

(defun json-enum-form (writer value field)
  "What stands for VALUE, one of the enum of FIELD."
  (let* ((enum (field-referent field))
         (number (checked-enum-number writer value field))
         (keyword (if (keywordp value) value (gethash number (enum-keywords enum)))))
    (cond ((null-enum-p field) :null)
          ((and keyword (not (writer-numeric-enums-p writer)))
           (or (gethash keyword (enum-json-names enum))
               (gethash keyword (enum-names enum))))
          (t number))))

(defun json-value-form (writer value field)
  "What stands for VALUE, one value of FIELD."
  (ecase (resolve-field field)
    (:scalar (json-scalar-form writer value (field-type field)))
    (:enum (json-enum-form writer value field))
    (:message
     (check-submessage writer value field)
     (json-message-form writer value))))

(defun call-inside (writer function)
  "What FUNCTION returns, called one level deeper than WRITER is.  Signals an ENCODE-ERROR if
that is too deep."
  (let ((form nil))
    (call-nested writer (lambda (writer)
                          (declare (ignore writer))
                          (setf form (funcall function))))
    form))

(defun json-list-form (writer values field)
  "What stands for VALUES, all that the repeated FIELD has."
  (check-values writer values)
  (call-inside writer (lambda ()
                        (map 'vector (lambda (value) (json-value-form writer value field)) values))))

(defun json-key-form (writer key type)
  "What stands for KEY, of the scalar TYPE, as the name of a value in an object."
  (case type
    (:string (json-text-form writer key))
    (:bool (string-downcase (json-boolean-form writer key)))
    (t
     (check-integer writer key type)
     (format nil "~D" key))))

(defun json-map-form (writer table field)
  "What stands for TABLE, a hash table, as the map FIELD."
  (let ((keys (sorted-keys writer table)))
    (call-inside writer
                 (lambda ()
                   (cons :object
                         (loop for key in keys
                               collect (cons (json-key-form writer key (field-key-type field))
                                             (json-value-form writer (gethash key table)
                                                              (field-value-field field)))))))))

(defun json-member-name (writer field)
  "The name of FIELD."
  (cond ((field-extension-p field) (concatenate 'string "[" (field-schema-name field) "]"))
        ((writer-schema-names-p writer) (field-schema-name field))
        (t (field-json-name field))))

(defun json-field-form (writer value field)
  "What stands for VALUE, all that a message has for FIELD."
  (ecase (field-label field)
    ((:optional :required) (json-value-form writer value field))
    (:repeated (json-list-form writer value field))
    (:map (json-map-form writer value field))))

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

(defun json-pairs (writer message)
  "The names and values that stand for the fields of MESSAGE."
  (loop for (value field) in (json-members writer message)
        do (push (field-name field) (writer-path writer))
        collect (cons (json-member-name writer field) (json-field-form writer value field))
        do (pop (writer-path writer))))

;;; Well-known types

(defun call-with-valid-value (writer message function)
  "Call FUNCTION.  An INVALID-VALUE from it is an ENCODE-ERROR about MESSAGE."
  (handler-case (funcall function)
    (invalid-value (condition)
      (fail-writing writer message (invalid-value-reason condition)))))

(defun json-parts-form (writer message check write)
  "What stands for MESSAGE, a Timestamp or a Duration that CHECK looks at and whose parts
WRITE writes."
  (multiple-value-bind (seconds nanoseconds)
      (call-with-valid-value writer message (lambda () (time-parts message check)))
    (with-output-to-string (stream)
      (funcall write seconds nanoseconds stream))))

(defun json-mask-form (writer message)
  "What stands for MESSAGE, a FieldMask."
  (let ((paths (numbered-value message 1)))
    (check-values writer paths)
    (format nil "~{~A~^,~}"
            (map 'list (lambda (path)
                         (or (and (stringp path) (camel-path path))
                             (fail-writing writer path "JSON can't show this path of a FieldMask")))
                 paths))))

(defun json-any-value-form (writer message)
  "What stands for MESSAGE, a Value."
  (let* ((number (held-number message))
         (value (and number (numbered-value message number))))
    (cond ((null number) (fail-writing writer message "a Value has to hold something"))
          ((= number 1) :null)
          ((and (= number 2)
                (not (eq (classify-bits *double-format* (real-bits writer value :double)) :finite)))
           (fail-writing writer value "a Value can't show an infinity or a NaN in JSON"))
          (t (json-value-form writer value (find-field-numbered (class-of message) number))))))

(defun json-packed-form (writer message)
  "What stands for the message in MESSAGE, an Any, with its type."
  (let ((packed (handler-case (unpack-any message :max-size nil :check-required nil
                                                  :max-depth (writer-depth-left writer))
                  ((or unknown-type decode-error) (condition)
                    (fail-writing writer message
                                  (format nil "it can't be unpacked: ~A"
                                          (string-right-trim "." (princ-to-string condition))))))))
    (list* :object
           (cons "@type" (json-text-form writer (numbered-value message 1)))
           (if (json-kind (class-of packed))
               (list (cons "value" (json-message-form writer packed)))
               (json-pairs writer packed)))))

(defun json-any-form (writer message)
  "What stands for MESSAGE, an Any."
  (let ((url (numbered-value message 1)) (value (numbered-value message 2)))
    (unless (stringp url)
      (fail-value writer url "a type URL, a string"))
    (check-octets writer value)
    (if (and (string= url "") (zerop (length value)))
        (list :object)
        (call-inside writer (lambda () (json-packed-form writer message))))))

(defun json-message-form (writer message)
  "What stands for MESSAGE."
  (let ((class (class-of message)))
    (flet ((held (function)
             (funcall function writer (numbered-value message 1) (find-field-numbered class 1))))
      (ecase (json-kind class)
        ((nil) (cons :object (call-inside writer (lambda () (json-pairs writer message)))))
        (:any (json-any-form writer message))
        (:value (json-any-value-form writer message))
        (:struct (held #'json-map-form))
        (:list-value (held #'json-list-form))
        (:wrapper (held #'json-value-form))
        (:timestamp (json-parts-form writer message #'check-timestamp #'write-timestamp))
        (:duration (json-parts-form writer message #'check-duration #'write-duration))
        (:field-mask (json-mask-form writer message))))))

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
  (let ((*print-base* 10) (*print-radix* nil))
    (shasht:write-json* (json-message-form (make-json-writer max-depth max-depth check-required
                                                             defaults numeric-enums schema-names)
                                           message)
                        :stream nil :pretty nil :ascii-encoding nil
                        :true-values '(:true) :false-values '(:false) :null-values '(:null)
                        :empty-array-values '() :empty-object-values '() :array-tags '()
                        :object-alist-tags '(:object) :object-plist-tags '()
                        :alist-as-object nil :plist-as-object nil)))
