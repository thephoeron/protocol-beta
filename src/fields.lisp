;;;; src/fields.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; What a program does with the fields of a message, besides reading and
;;; setting them through accessors.

(defun find-message-class (class)
  "The message class that CLASS, a class or its name, stands for.  Signals a
TYPE-ERROR if it is none."
  (let ((found (if (symbolp class) (find-class class nil) class)))
    (if (typep found 'message-class)
        found
        (error 'type-error :datum class :expected-type 'message-class))))

(defun find-message-type (name)
  "The message class that a schema calls NAME, a full name such as
\"google.protobuf.Any\", or NIL if there is none."
  (check-type name string)
  (values (gethash name *message-types*)))

(defun message-type-name (class)
  "What its schema calls CLASS, which is a message class, its name or a message: a full
name such as \"google.protobuf.Any\".  NIL if the class was defined without one."
  (class-schema-name (if (typep class 'message) (message-class-of class) (find-message-class class))))

(defun require-field (message name)
  "The FIELD of MESSAGE called NAME.  Signals a TYPE-ERROR if there is none."
  (require-named name (layout-by-name (class-layout (message-class-of message)))))

(defun require-named (name table)
  "The FIELD that TABLE, from the layout of a class, has for NAME.  Signals a
TYPE-ERROR if there is none."
  (or (gethash name table)
      (error 'type-error :datum name
                         :expected-type `(member ,@(loop for name being the hash-keys of table
                                                         collect name)))))

(defun default-value-p (field value)
  "True if VALUE is the one that FIELD, which has implicit presence and holds no
message, leaves out.  A negative zero is not: it isn't the same bits as zero."
  (if (eq (field-kind field) :enum)
      (eql 0 (value-number (field-referent field) value))
      (case (field-type field)
        ((:string :bytes) (and (typep value 'vector) (zerop (length value))))
        (:bool (null value))
        ;; By its bits: some Lisps can't compare a NaN with zero.
        ((:float :double)
         (and (typep value '(or real float-sentinel))
              (eql 0 (if (eq (field-type field) :float) (single-bits value) (double-bits value)))))
        (t (eql value 0)))))

(defun present-p (field value)
  "True if VALUE, what the slot of FIELD holds, is something to write."
  (resolve-field field)
  (case (field-label field)
    ;; What is no sequence or hash table counts, so that the encoder refuses it.
    (:repeated (not (and (typep value 'sequence) (zerop (length value)))))
    (:map (not (and (hash-table-p value) (zerop (hash-table-count value)))))
    (t (cond ((eq (field-kind field) :message) (and value t))
             ((field-implicit-p field) (not (default-value-p field value)))
             (t t)))))

(defun field-set-p (message name)
  "True if the field NAME of MESSAGE is set, which is to say that it would be
written.  A repeated field or a map is set if it isn't empty, a field that holds
a message if that isn't NIL, and one with implicit presence if its value isn't
the default."
  (set-p message (require-field message name)))

(defun set-p (message field)
  "True if FIELD of MESSAGE would be written."
  (and (field-bound-p message field)
       (present-p field (field-value message field))))

(defun clear-field (message name)
  "Unset the field NAME of MESSAGE, and return MESSAGE."
  (unset-field message (require-field message name))
  message)

(defun oneof-case (message oneof)
  "The name of the field that is set in the oneof called ONEOF of MESSAGE, or NIL.
Signals a TYPE-ERROR if there is no such oneof."
  (let ((fields (layout-fields (class-layout (message-class-of message)))))
    (unless (and oneof (find oneof fields :key #'field-oneof))
      (error 'type-error :datum oneof
                         :expected-type `(member ,@(remove-duplicates
                                                    (remove nil (map 'list #'field-oneof fields))))))
    (let ((field (find-if (lambda (field)
                            (and (eq (field-oneof field) oneof) (set-p message field)))
                          fields)))
      (and field (field-name field)))))

(defun unknown-fields (message)
  "The fields of MESSAGE that its class doesn't have, as the octets they were read
from, in order.  They are written back after the fields it has."
  (message-class-of message)
  (or (%unknown-fields message)
      (make-array 0 :element-type 'octet)))

(defun check-fields (octets)
  "Signal a DECODE-ERROR if OCTETS aren't fields."
  (let ((reader (make-octet-reader octets :max-size nil)))
    (loop until (reader-done-p reader)
          do (multiple-value-call #'skip-value reader (read-tag reader)))))

(defun (setf unknown-fields) (octets message)
  "Replace the unknown fields of MESSAGE with OCTETS, or remove them if it is NIL.
Signals a DECODE-ERROR if OCTETS aren't fields."
  (message-class-of message)
  (let ((octets (coerce-octets (or octets #()))))
    (check-fields octets)
    (setf (%unknown-fields message) (and (plusp (length octets)) octets))))

;;; Extensions

(defun ensure-extension (name class &rest options
                         &key number field-type label default packed delimited verify-utf-8
                           schema-name json-name)
  "Define or redefine the extension NAME, a symbol, of the message class CLASS, or
of the class it names, and return NAME.  The options mean what they do for a
slot, but the schema's name for an extension is a full one.  Signals
INVALID-FIELD-DEFINITION if they don't describe a valid field, or if CLASS has another
field with that number."
  (declare (ignore number field-type label default packed delimited verify-utf-8 schema-name
                   json-name))
  (check-type name (and symbol (not null)))
  (let* ((class (find-message-class class))
         (old (class-extensions class))
         (set-p (message-set-class-p class))
         (problem (field-problem options (if set-p (- (ash 1 31) 2) +max-field-number+))))
    (flet ((refuse (reason)
             (error 'invalid-field-definition :class-name (class-name class) :slot-name name
                                              :reason reason)))
      (when problem
        (refuse problem))
      (when (eq (getf options :label) :required)
        (refuse "an extension can't be required"))
      (when (and set-p (not (and (eq (getf options :label :optional) :optional)
                                 (symbolp (getf options :field-type))
                                 (not (scalar-type-p (getf options :field-type))))))
        (refuse "an extension of a MessageSet holds one message")))
    (setf (class-extensions class)
          (append (remove name old :key #'field-name)
                  (list (apply #'options-field name t options))))
    (forget-layout class)
    (handler-bind ((error (lambda (condition)
                            (declare (ignore condition))
                            (setf (class-extensions class) old))))
      (class-layout class))
    name))

(defun require-extension (message name)
  "The FIELD of the extension NAME of MESSAGE.  Signals a TYPE-ERROR if its class
has none."
  (require-named name (layout-extensions (class-layout (message-class-of message)))))

(defun extension-set-p (message name)
  "True if the extension NAME of MESSAGE is set, as FIELD-SET-P says of a field."
  (set-p message (require-extension message name)))

(defun clear-extension (message name)
  "Unset the extension NAME of MESSAGE, and return MESSAGE."
  (unset-field message (require-extension message name))
  message)

(defun extension (message name)
  "The value of the extension NAME of MESSAGE, or what it reads as if it isn't set."
  (values (field-value message (require-extension message name))))

(defun (setf extension) (value message name)
  "Set the extension NAME of MESSAGE to VALUE."
  (setf (field-value message (require-extension message name)) value))
