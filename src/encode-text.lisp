;;;; src/encode-text.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; From messages to Google's text format.  Fields come in order of number and the keys of
;;; maps sorted, as in ENCODE-JSON.LISP.

(defconstant +max-guesses+ 10
  "How deeply unknown octets are taken for messages.  Each level reads them once more.")

(defstruct (format-writer (:include text-writer) (:conc-name writer-) (:copier nil) (:predicate nil)
                          (:constructor make-format-writer
                              (stream max-depth depth-left check-required-p single-line-p
                               unknown-fields-p)))
  "A stream of characters and the options of ENCODE-TEXT.  EMPTY-P is true until the message
being written has a field."
  (stream nil :type stream :read-only t)
  (single-line-p nil :read-only t)
  (unknown-fields-p nil :read-only t)
  (empty-p t))

;;; Layout

(defun write-break (writer)
  "Write what comes before a field or a closing brace: a space, or a new line and two spaces
for each message around it."
  (let ((stream (writer-stream writer)))
    (cond ((writer-single-line-p writer) (write-char #\Space stream))
          (t (write-char #\Newline stream)
             (loop repeat (* 2 (- (writer-max-depth writer) (writer-depth-left writer)))
                   do (write-char #\Space stream))))))

(defun start-field (writer)
  "Write what comes before the name of a field: nothing, for the first of all."
  (unless (and (writer-empty-p writer)
               (= (writer-depth-left writer) (writer-max-depth writer)))
    (write-break writer))
  (setf (writer-empty-p writer) nil))

(defun write-text-block (writer function)
  "Write a space and braces, and between them the fields that FUNCTION writes."
  (write-string " {" (writer-stream writer))
  (setf (writer-empty-p writer) t)
  (call-nested writer (lambda (writer)
                        (declare (ignore writer))
                        (funcall function)))
  (unless (writer-empty-p writer)
    (write-break writer))
  (write-char #\} (writer-stream writer))
  (setf (writer-empty-p writer) nil))

;;; Values

(defun write-quoted (writer string write-control)
  "Write STRING in quotes.  WRITE-CONTROL, a function of a code and a stream, writes the
escape sequences of control characters.  Signals an ENCODE-ERROR if STRING holds half of a
surrogate pair."
  (when (find-if #'surrogate-p string)
    (fail-writing writer string "a string holds half of a surrogate pair"))
  (let ((stream (writer-stream writer)))
    (write-char #\" stream)
    (loop for char across string
          for code = (char-code char)
          do (cond ((or (char= char #\") (char= char #\\))
                    (write-char #\\ stream)
                    (write-char char stream))
                   ((or (< code 32) (= code 127)) (funcall write-control code stream))
                   (t (write-char char stream))))
    (write-char #\" stream)))

(defun write-text-control (code stream)
  "Write the escape sequence for CODE, an octet."
  (case code
    (10 (write-string "\\n" stream))
    (13 (write-string "\\r" stream))
    (9 (write-string "\\t" stream))
    (t (format stream "\\~3,'0O" code))))

(defun write-text-octets (writer octets)
  "Write OCTETS as a string, with escape sequences for all but the characters of ASCII."
  (let ((stream (writer-stream writer)))
    (write-char #\" stream)
    (map nil (lambda (octet)
               (cond ((or (= octet 34) (= octet 92))
                      (write-char #\\ stream)
                      (write-char (code-char octet) stream))
                     ((<= 32 octet 126) (write-char (code-char octet) stream))
                     (t (write-text-control octet stream))))
         octets)
    (write-char #\" stream)))

(defun write-text-real (writer value type)
  "Write VALUE, a :FLOAT or a :DOUBLE."
  (let* ((format (if (eq type :float) *single-format* *double-format*))
         (bits (real-bits writer value type))
         (stream (writer-stream writer)))
    (ecase (classify-bits format bits)
      (:finite (write-float-bits format bits stream))
      (:infinity (write-string "inf" stream))
      (:-infinity (write-string "-inf" stream))
      (:nan (write-string "nan" stream)))))

(defun write-text-scalar (writer value type verify-p)
  "Write VALUE, which has the scalar TYPE.  A string may be given as octets, as a decoder does
with one that isn't UTF-8, unless VERIFY-P."
  (let ((stream (writer-stream writer)))
    (case type
      (:bool
       (check-boolean writer value)
       (write-string (if value "true" "false") stream))
      ((:float :double) (write-text-real writer value type))
      (:string
       (cond ((stringp value) (write-quoted writer value #'write-text-control))
             ((and (not verify-p) (octets-p value)) (write-text-octets writer value))
             (t (fail-value writer value "a string"))))
      (:bytes
       (check-octets writer value)
       (write-text-octets writer value))
      (t
       (check-integer writer value type)
       (format stream "~D" value)))))

(defun write-text-enum (writer value field)
  "Write VALUE, one of the enum of FIELD: its name, or its number if it has none."
  (let* ((enum (field-referent field))
         (number (checked-enum-number writer value field))
         (keyword (if (keywordp value) value (gethash number (enum-keywords enum))))
         (stream (writer-stream writer)))
    (if keyword
        (write-string (gethash keyword (enum-names enum)) stream)
        (format stream "~D" number))))

(defun write-text-value (writer value field)
  "Write VALUE, one value of FIELD, after its name."
  (let ((stream (writer-stream writer)))
    (ecase (resolve-field field)
      (:scalar
       (write-string ": " stream)
       (write-text-scalar writer value (field-type field) (field-verify-p field)))
      (:enum
       (write-string ": " stream)
       (write-text-enum writer value field))
      (:message
       (check-submessage writer value field)
       (write-text-block writer (lambda () (write-text-members writer value)))))))

(defun write-text-entry (writer key value field)
  "Write KEY and VALUE, an entry of the map FIELD, after its name."
  (write-text-block writer
                    (lambda ()
                      (start-field writer)
                      (write-string "key: " (writer-stream writer))
                      (write-text-scalar writer key (field-key-type field) t)
                      (start-field writer)
                      (write-string "value" (writer-stream writer))
                      (write-text-value writer value (field-value-field field)))))

;;; Unknown fields.  Nothing says what a value was, so this is for people to read: the text
;;; can't be read back.

(defun fields-p (octets)
  "True if OCTETS could be fields."
  (and (plusp (length octets))
       (handler-case (progn (check-fields octets) t)
         (decode-error () nil))))

(defun write-unknown-value (writer reader wire-type guesses)
  "Write the value that READER is at, after the number of its field.  WIRE-TYPE is that of
its tag.  Octets that could be a message are taken for one, down to GUESSES levels."
  (let ((stream (writer-stream writer)))
    (cond ((= wire-type +varint+) (format stream ": ~D" (read-varint reader)))
          ((= wire-type +fixed32+) (format stream ": 0x~(~8,'0X~)" (read-fixed reader 4)))
          ((= wire-type +fixed64+) (format stream ": 0x~(~16,'0X~)" (read-fixed reader 8)))
          ((= wire-type +group-start+)
           (write-text-block writer (lambda () (write-unknown-fields writer reader guesses))))
          (t (let ((octets (read-octets reader (read-length reader))))
               (cond ((and (plusp guesses) (plusp (writer-depth-left writer)) (fields-p octets))
                      (write-text-block writer
                                        (lambda ()
                                          (write-unknown-fields writer
                                                                (make-octet-reader octets :max-size nil)
                                                                (1- guesses)))))
                     (t (write-string ": " stream)
                        (write-text-octets writer octets))))))))

(defun write-unknown-fields (writer reader guesses)
  "Write the fields that READER is at, up to its end or that of a group, by number."
  (loop until (reader-done-p reader)
        do (multiple-value-bind (number wire-type) (read-tag reader)
             (when (= wire-type +group-end+)
               (return))
             (start-field writer)
             (format (writer-stream writer) "~D" number)
             (write-unknown-value writer reader wire-type guesses))))

;;; Messages

(defun expandable-message (writer message)
  "The message in MESSAGE, an Any, if the text format can show all of it and its type URL, or
NIL."
  (let ((url (numbered-value message 1)) (value (numbered-value message 2)))
    (and (stringp url)
         (find #\/ url)
         (every #'url-character-p url)
         (bracketed-name-p url)
         (octets-p value)
         (plusp (writer-depth-left writer))
         (handler-case (unpack-any message :max-size nil :check-required nil :unknown-fields :error
                                           :max-depth (1- (writer-depth-left writer)))
           ((or unknown-type decode-error) () nil)))))

(defun write-text-members (writer message)
  "Write the fields of MESSAGE."
  (let* ((stream (writer-stream writer))
         (class (class-of message))
         (packed (and (eq (well-known-kind class) :any) (expandable-message writer message))))
    (cond (packed
           (start-field writer)
           (format stream "[~A]" (numbered-value message 1))
           (write-text-block writer (lambda () (write-text-members writer packed))))
          (t
           (map-set-fields (lambda (value field) (write-text-field writer value field class))
                           writer message (writer-check-required-p writer))))
    (when (and (writer-unknown-fields-p writer) (%unknown-fields message))
      (write-unknown-fields writer (make-octet-reader (%unknown-fields message) :max-size nil)
                            +max-guesses+))))

(defun write-text-field (writer value field class)
  "Write VALUE, all that a message of CLASS has for FIELD, with its name each time."
  (let ((name (cond ((field-extension-p field)
                     (concatenate 'string "[" (extension-name (class-layout class) field) "]"))
                    ((group-name class field))
                    (t (field-schema-name field)))))
    (flet ((start ()
             (start-field writer)
             (write-string name (writer-stream writer))))
      (ecase (field-label field)
        ((:optional :required)
         (start)
         (write-text-value writer value field))
        (:repeated
         (check-values writer value)
         (map nil (lambda (element)
                    (start)
                    (write-text-value writer element field))
              value))
        (:map
         (dolist (key (sorted-keys writer value))
           (start)
           (write-text-entry writer key (gethash key value) field)))))))

(defun encode-text (message &key (max-depth +default-max-depth+) (check-required t)
                                 single-line unknown-fields)
  "MESSAGE as a string in Google's text format.  Signals an ENCODE-ERROR if it holds what its
fields can't, messages nested deeper than MAX-DEPTH, or, unless CHECK-REQUIRED is NIL, lacks
a required field.

Each field has a line of its own, unless SINGLE-LINE.  With UNKNOWN-FIELDS, fields that the
class doesn't have are written too, by number and as well as can be guessed, and
DECODE-TEXT can't read them."
  (check-type max-depth (integer 0))
  (message-class-of message)
  (with-output-to-string (stream)
    (let ((*print-base* 10) (*print-radix* nil)
          (writer (make-format-writer stream max-depth max-depth check-required single-line
                                      unknown-fields)))
      (write-text-members writer message)
      (unless (or single-line (writer-empty-p writer))
        (write-char #\Newline stream)))))
