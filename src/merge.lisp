;;;; src/merge.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; Merging, by the rules a decoder follows for two encodings one after the
;;; other.

(defun copied (field value)
  "A value of FIELD equal to VALUE that shares nothing with it."
  (cond ((eq (resolve-field field) :message)
         (merge-message (make-instance (message-class-of value)) value))
        ((typep value 'vector) (copy-seq value))
        (t value)))

(defun merge-field (target source field)
  "Merge what SOURCE holds for FIELD into TARGET."
  (let ((value (field-value source field))
        (value-field (field-value-field field)))
    (ecase (field-label field)
      ((:optional :required)
       (let ((old (and (eq (resolve-field field) :message)
                       (field-bound-p target field)
                       (field-value target field))))
         (cond (old (merge-message old value))
               (t (setf (field-value target field) (copied field value))
                  (when (field-oneof field)
                    (clear-oneof-siblings target (field-name field)))))))
      (:repeated
       (map nil (lambda (element) (add-value target field (copied field element))) value))
      (:map
       (loop with table = (field-value target field)
             for key being the hash-keys of value using (hash-value element)
             do (setf (gethash (if (stringp key) (copy-seq key) key) table)
                      (copied value-field element)))))))

(defun merge-message (target source)
  "Merge SOURCE into TARGET, a message of the same class, and return TARGET.  A
field that is set in SOURCE replaces the one in TARGET, but the values of a
repeated field are added, the entries of a map are added or replaced, and a
message is merged.  SOURCE stays as it is, and shares nothing with TARGET.  It must
not contain itself."
  (let ((class (message-class-of target)))
    (unless (eq (message-class-of source) class)
      (error 'type-error :datum source :expected-type (class-name class)))
    ;; Merged with itself, a repeated field would change while MAP reads it, which
    ;; the standard leaves undefined.
    (when (eq target source)
      (setf source (merge-message (make-instance class) source)))
    (loop for field across (layout-fields (class-layout class))
          do (when (set-p source field)
               (merge-field target source field)))
    (let ((octets (%unknown-fields source)))
      (when octets
        (append-unknown target octets 0 (length octets))
        (finish-unknown target)))
    target))
