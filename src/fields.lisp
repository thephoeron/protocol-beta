;;;; src/fields.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; What a program does with the fields of a message, besides reading and
;;; setting them through accessors.

(defun require-field (message name)
  "The FIELD of MESSAGE called NAME.  Signals a TYPE-ERROR if there is none."
  (let ((class (message-class-of message)))
    (or (find-field class name)
        (error 'type-error :datum name
                           :expected-type `(member ,@(map 'list #'field-name
                                                          (layout-fields (class-layout class))))))))

(defun default-value-p (field value)
  "True if VALUE is the one that FIELD, which has implicit presence and holds no
message, leaves out.  A negative zero is not: it isn't the same bits as zero."
  (if (eq (field-kind field) :enum)
      (eql 0 (value-number (field-referent field) value))
      (case (field-type field)
        ((:string :bytes) (and (typep value 'vector) (zerop (length value))))
        (:bool (null value))
        ((:float :double) (and (realp value) (zerop value)
                               (eql 0 (double-bits value))))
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
  (let ((field (require-field message name)))
    (and (slot-boundp message name)
         (present-p field (slot-value message name)))))

(defun clear-field (message name)
  "Unset the field NAME of MESSAGE, and return MESSAGE."
  (require-field message name)
  (slot-makunbound message name)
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
                            (and (eq (field-oneof field) oneof)
                                 (field-set-p message (field-name field))))
                          fields)))
      (and field (field-name field)))))

(defun unknown-fields (message)
  "The fields of MESSAGE that its class doesn't have, as the octets they were read
from, in order.  They are written back after the fields it has."
  (message-class-of message)
  (or (%unknown-fields message)
      (make-array 0 :element-type 'octet)))

(defun (setf unknown-fields) (octets message)
  "Replace the unknown fields of MESSAGE with OCTETS, or remove them if it is NIL.
Signals a DECODE-ERROR if OCTETS aren't fields."
  (message-class-of message)
  (let ((octets (coerce-octets (or octets #()))))
    (let ((reader (make-octet-reader octets :max-size nil)))
      (loop until (reader-done-p reader)
            do (multiple-value-call #'skip-value reader (read-tag reader))))
    (setf (slot-value message 'unknown-fields) (and (plusp (length octets)) octets))))
