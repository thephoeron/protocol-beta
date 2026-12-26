;;;; src/decode-text.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; From Google's text format to messages.  As in DECODE-JSON.LISP, a value that the reader
;;; is asked to ignore comes back as :UNKNOWN from the functions here.

;;; Scalars and enums

(defun read-text-integer (reader type)
  "Read an integer of the scalar TYPE."
  (let* ((start (reader-position reader))
         (minus-p (read-minus reader)))
    (when (and minus-p (member type '(:uint32 :uint64 :fixed32 :fixed64)))
      (fail-text-at reader start "The type ~(~A~) has no negative numbers" type))
    (multiple-value-bind (value kind) (read-text-number reader)
      (let ((end (reader-position reader)))
        (setf (reader-position reader) start)
        (when (eq kind :float)
          (fail-text reader "The type ~(~A~) needs an integer" type))
        (prog1 (number-as reader type (if minus-p (negated value) value))
          (setf (reader-position reader) end))))))

(defun read-text-real (reader type)
  "Read a :FLOAT or a :DOUBLE.  A number too large for it is infinite."
  (let* ((minus-p (read-minus reader))
         (start (reader-position reader))
         (word (read-word reader))
         (value (if word
                    (or (special-number word) (fail-text-at reader start "~S isn't a number" word))
                    (multiple-value-bind (value kind) (read-text-number reader)
                      (when (eq kind :radix)
                        (fail-text-at reader start "The type ~(~A~) needs a decimal number" type))
                      value))))
    (let ((value (if (and minus-p (not (eq value :nan))) (negated value) value)))
      (if (eq type :float)
          (bits-single (or (single-bits value) (single-bits (if minus-p :-infinity :infinity))))
          (bits-double (or (double-bits value) (double-bits (if minus-p :-infinity :infinity))))))))

(defun read-text-boolean (reader)
  "Read a boolean: a word, or the integer 0 or 1."
  (let* ((start (reader-position reader)) (word (read-word reader)))
    (cond ((member word '("true" "True" "t") :test #'equal) t)
          ((member word '("false" "False" "f") :test #'equal) nil)
          (t (let ((number (and (null word) (read-text-integer reader :uint32))))
               (case number
                 (0 nil)
                 (1 t)
                 (t (fail-text-at reader start "This is neither true nor false"))))))))

(defun read-text-octets (reader)
  "Read the value of a field of type bytes."
  (let ((value (read-text-string reader)))
    (if (stringp value) (string-octets value) value)))

(defun read-text-characters (reader verify-p)
  "Read the value of a field of type string.  Returns its octets if this Lisp has no string
for them, or with VERIFY-P signals the DECODE-ERROR that says why."
  (let* ((start (reader-position reader)) (value (read-text-string reader)))
    (if (stringp value)
        value
        (multiple-value-bind (string problem) (decode-utf-8 value 0 (length value))
          (cond (string)
                (verify-p
                 (setf (reader-position reader) start)
                 (fail reader problem))
                (t value))))))

(defun read-text-scalar (reader type verify-p)
  "Read a value of the scalar TYPE.  VERIFY-P is as for READ-TEXT-CHARACTERS."
  (case type
    ((:float :double) (read-text-real reader type))
    (:bool (read-text-boolean reader))
    (:string (read-text-characters reader verify-p))
    (:bytes (read-text-octets reader))
    (t (read-text-integer reader type))))

(defun read-text-enum (reader enum)
  "Read a value of ENUM: a name or a number.  Returns :UNKNOWN for one it doesn't have if
READER is to discard those."
  (let* ((start (reader-position reader)) (word (read-word reader)))
    (cond ((if word
               (values (gethash word (enum-named enum)))
               (number-value enum (read-text-integer reader :int32))))
          ((eq (reader-unknown-fields reader) :discard) :unknown)
          (t (fail-text-at reader start "The enum ~S has no such value" (enum-name enum))))))

;;; Lists and blocks

(defun read-text-list (reader function)
  "Step over a list, whose first bracket READER is past, calling FUNCTION where each element
starts."
  (skip-gaps reader)
  (unless (take-char-p reader #\])
    (loop
      (funcall function)
      (skip-gaps reader)
      (when (take-char-p reader #\])
        (return))
      (unless (take-char-p reader #\,)
        (fail-text reader "Expected \",\" or \"]\" but found ~A" (char-text (next-char reader))))
      (skip-gaps reader))))

(defun read-text-members (reader close function)
  "Step over fields up to the character CLOSE, or to the end if it is NIL, calling FUNCTION
where each starts."
  (loop
    (let ((char (skip-gaps reader)))
      (cond ((eql char close)
             (take-char reader)
             (return))
            ((null char) (fail-text reader "Expected \"~A\" but found the end" close)))
      (funcall function)
      (skip-gaps reader)
      (or (take-char-p reader #\,) (take-char-p reader #\;)))))

(defun read-text-block (reader function)
  "Step over a message in braces or angle brackets, calling FUNCTION where each of its fields
starts."
  (let ((close (case (skip-gaps reader)
                 (#\{ #\})
                 (#\< #\>)
                 (t (fail-text reader "Expected \"{\" but found ~A" (char-text (next-char reader)))))))
    (take-char reader)
    (descend reader)
    (read-text-members reader close function)
    (ascend reader)))

(defun read-colon (reader needed-p)
  "Step over the colon after a name, and up to the value.  It can be missing unless
NEEDED-P.  Returns true if it is there."
  (skip-gaps reader)
  (let ((colon-p (take-char-p reader #\:)))
    (when (and needed-p (not colon-p))
      (fail-text reader "Expected \":\" but found ~A" (char-text (next-char reader))))
    (skip-gaps reader)
    colon-p))

(defun read-field-name (reader)
  "Step over the name of a field that isn't an extension, and return it."
  (or (read-word reader)
      (fail-text reader "Expected the name of a field but found ~A"
                 (char-text (next-char reader)))))

;;; Fields to ignore

(defun skip-text-scalar (reader)
  "Step over a scalar of any type."
  (if (member (next-char reader) '(#\" #\'))
      (read-text-string reader)
      (let* ((start (reader-position reader))
             (minus-p (read-minus reader))
             (word (read-word reader)))
        (cond ((null word) (read-text-number reader))
              ((and minus-p (not (special-number word)))
               (fail-text-at reader start "\"-~A\" isn't a number" word))))))

(defun skip-text-value (reader colon-p)
  "Step over one value of any type.  Only a message can come without a colon, which COLON-P
says was there."
  (if (and colon-p (not (member (next-char reader) '(#\{ #\<))))
      (skip-text-scalar reader)
      (read-text-block reader (lambda () (skip-text-field reader)))))

(defun skip-text-field-value (reader)
  "Step over what follows the name of a field of any type."
  (let ((colon-p (read-colon reader nil)))
    (if (take-char-p reader #\[)
        (read-text-list reader (lambda () (skip-text-value reader colon-p)))
        (skip-text-value reader colon-p))))

(defun skip-text-field (reader)
  "Step over a field of any name and type."
  (if (next-char-p reader #\[)
      (read-bracketed-name reader)
      (read-field-name reader))
  (skip-text-field-value reader))

(defun ignore-text-field (reader start ignored-p control name)
  "Step over the value of a field that a message doesn't have, if IGNORED-P or READER is to
discard those.  If not, signal INVALID-TEXT at START.  CONTROL says it, with NAME."
  (if (or ignored-p (eq (reader-unknown-fields reader) :discard))
      (skip-text-field-value reader)
      (fail-text-at reader start control name)))

;;; Fields and messages

(defun read-text-value (reader field)
  "Read one value of FIELD."
  (ecase (resolve-field field)
    (:scalar (read-text-scalar reader (field-type field) (field-verify-p field)))
    (:enum (read-text-enum reader (field-referent field)))
    (:message (read-text-message reader (field-referent field)))))

(defun value-default (field)
  "What the value of an entry of a map is if it isn't given.  FIELD is that of the values."
  (if (eq (resolve-field field) :message)
      (make-instance (field-referent field))
      (field-default-value field)))

(defun read-text-entry (reader field table)
  "Read an entry of the map FIELD, and put it into TABLE."
  (let ((value-field (field-value-field field))
        (key nil) (key-p nil) (value nil) (value-p nil))
    (flet ((refuse-second (start)
             (fail-text-at reader start "This entry has a second one")))
      (read-text-block
       reader
       (lambda ()
         (let* ((start (reader-position reader)) (name (read-field-name reader)))
           (cond ((string= name "key")
                  (when key-p
                    (refuse-second start))
                  (read-colon reader t)
                  (setf key (read-text-scalar reader (field-key-type field) t)
                        key-p t))
                 ((string= name "value")
                  (when value-p
                    (refuse-second start))
                  (read-colon reader (not (eq (resolve-field value-field) :message)))
                  (setf value (read-text-value reader value-field)
                        value-p t))
                 (t (ignore-text-field reader start nil "An entry of a map has no field ~S"
                                       name)))))))
    (unless (eq value :unknown)
      (setf (gethash (if key-p key (type-default (field-key-type field))) table)
            (if value-p value (value-default value-field))))))

(defun read-text-field (reader message field seen)
  "Read the value of FIELD of MESSAGE.  SEEN has the fields that it has a value for already."
  (let ((start (reader-position reader))
        (label (field-label field)))
    (read-colon reader (not (or (eq label :map) (eq (resolve-field field) :message))))
    (flet ((read-one ()
             (if (eq label :map)
                 (read-text-entry reader field (field-value message field))
                 (let ((value (read-text-value reader field)))
                   (cond ((eq value :unknown))
                         ((eq label :repeated) (add-value message field value))
                         (t (setf (field-value message field) value)))))))
      (cond ((not (member label '(:repeated :map)))
             (let ((value-start (reader-position reader)))
               (setf (reader-position reader) start)
               (mark-seen reader seen field)
               (setf (reader-position reader) value-start)
               (read-one)))
            ((take-char-p reader #\[) (read-text-list reader #'read-one))
            (t (read-one))))))

(defun group-name (class field)
  "What the text format calls FIELD of CLASS if it is what proto2 calls a group: the name of
its type, which is declared where the field is and has the field's name in lower case.
NIL if it isn't one."
  (when (and (field-delimited-p field) (eq (resolve-field field) :message))
    (let* ((type (class-schema-name (field-referent field)))
           (scope (class-schema-name class))
           (dot (and type (position #\. type :from-end t))))
      (when (and scope dot
                 (string= scope (subseq type 0 dot))
                 (string= (string-downcase (subseq type (1+ dot))) (field-schema-name field)))
        (subseq type (1+ dot))))))

(defun extension-name (layout field)
  "What the text format calls FIELD, an extension in LAYOUT: its full name.  In a MessageSet,
one that is declared inside the type of its messages has the name of that type, as protoc
gives it."
  (let ((name (field-schema-name field)))
    (or (and (layout-message-set-p layout)
             (eq (resolve-field field) :message)
             (let ((type (class-schema-name (field-referent field))))
               (and (equal type (subseq name 0 (position #\. name :from-end t)))
                    type)))
        name)))

(defun text-extension (layout name)
  "The FIELD of the extension in LAYOUT that the text format calls NAME, or NIL."
  (or (gethash name (layout-extension-names layout))
      (and (layout-message-set-p layout)
           (find name (layout-fields layout) :key (lambda (field) (extension-name layout field))
                                             :test #'string=))))

(defun text-field (class name)
  "The FIELD of CLASS that the text format calls NAME, or NIL."
  (let ((names (layout-schema-names (class-layout class))))
    (or (gethash name names)
        (let ((field (gethash (string-downcase name) names)))
          (and field (equal name (group-name class field)) field)))))

(defun read-text-any (reader message url start seen)
  "Read the message for URL, whose brackets are at START, into MESSAGE, an Any."
  (let ((class (find-message-type (url-type-name url)))
        (fields (list (find-field-numbered (class-of message) 1)
                      (find-field-numbered (class-of message) 2)))
        (position (reader-position reader)))
    (setf (reader-position reader) start)
    (unless class
      (fail-text reader "There is no message class for the type URL ~S" url))
    (dolist (field fields)
      (mark-seen reader seen field))
    (setf (reader-position reader) position)
    (read-colon reader nil)
    (let ((packed (read-text-message reader class)))
      (set-numbered-value message 1 url)
      (set-numbered-value message 2 (packed-octets reader packed)))))

(defun read-text-member (reader message seen)
  "Read one field of MESSAGE, with its name.  SEEN has the fields that it has a value for
already."
  (let* ((start (reader-position reader))
         (class (class-of message))
         (layout (class-layout class))
         (bracket-p (next-char-p reader #\[))
         (name (if bracket-p (read-bracketed-name reader) (read-field-name reader)))
         (url-p (find #\/ name))
         (field (cond (url-p nil)
                      (bracket-p (text-extension layout name))
                      (t (text-field class name)))))
    (cond ((and url-p (eq (well-known-kind class) :any))
           (read-text-any reader message name start seen))
          (field
           (push (field-name field) (reader-path reader))
           (read-text-field reader message field seen)
           (pop (reader-path reader)))
          (bracket-p (ignore-text-field reader start nil "There is no extension ~S here" name))
          (t (ignore-text-field reader start
                                (member name (layout-reserved-names layout) :test #'string=)
                                "There is no field ~S" name)))))

(defun read-text-message (reader class)
  "Read a message of CLASS, with its braces."
  (let ((message (make-instance class)) (seen (make-hash-table :test 'eq)))
    (read-text-block reader (lambda () (read-text-member reader message seen)))
    message))

(defun decode-text (class text &key (max-size +default-max-size+) (max-depth +default-max-depth+)
                                    (unknown-fields :error) (check-required t))
  "The message of CLASS, a message class or its name, that TEXT, a string or its octets in
UTF-8, stands for in Google's text format.  Signals a DECODE-ERROR if it stands for none.

MAX-SIZE is the most characters or octets to read, or NIL for no limit, and MAX-DEPTH how
deeply messages may nest.  UNKNOWN-FIELDS says what to do with fields that the class doesn't
have, and with names that an enum doesn't have: signal an :ERROR or :DISCARD them.  Fields
whose names the schema reserves are left out without an error.  Unless CHECK-REQUIRED is NIL,
a missing required field is an error."
  (let* ((class (find-message-class class))
         (reader (make-text-reader text :max-size max-size :max-depth max-depth
                                        :unknown-fields unknown-fields
                                        :check-required check-required))
         (message (make-instance class))
         (seen (make-hash-table :test 'eq)))
    (read-text-members reader nil (lambda () (read-text-member reader message seen)))
    (when check-required
      (check-required reader message))
    message))
