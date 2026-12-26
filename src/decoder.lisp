;;;; src/decoder.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; From octets to messages.  A message is filled in place, field by field, in
;;; the order of the input: the last value of a field wins, the values of a
;;; repeated field add up, and those of a field that holds a message merge.  What
;;; the class doesn't know is kept, octet for octet.

(defstruct (decoder (:copier nil) (:predicate nil)
                    (:constructor make-decoder (reader unknown-fields strict-utf-8-p)))
  "A call to DECODE-MESSAGE: the reader, the options, whether any message read so far has
required fields, and the messages whose unknown fields are still a vector that grows."
  (reader nil :type octet-reader :read-only t)
  (unknown-fields :keep :type (member :keep :discard :error) :read-only t)
  (strict-utf-8-p nil :read-only t)
  (required-p nil)
  (growing '() :type list))

(defun new-message (decoder class)
  "A message of CLASS for DECODER to read."
  (when (layout-required-p (class-layout class))
    (setf (decoder-required-p decoder) t))
  (make-instance class))

;;; Unknown fields.  While a message is read, its slot holds a vector that grows.  A
;;; message that comes in a second piece keeps that until everything has been read:
;;; copying what it holds after each of very many pieces would take hours.

(defun append-unknown (message octets start end)
  "Add OCTETS from START to END to the unknown fields of MESSAGE."
  (let ((buffer (%unknown-fields message))
        (count (- end start)))
    (when (typep buffer '(or null octets))
      (let ((new (make-array (max 64 (* 2 (length buffer)))
                             :element-type 'octet :adjustable t :fill-pointer (length buffer))))
        (setf buffer (replace new (or buffer #()))
              (%unknown-fields message) buffer)))
    (let ((size (+ (fill-pointer buffer) count)))
      (when (> size (array-dimension buffer 0))
        (setf buffer (adjust-array buffer (* 2 size))))
      (setf (fill-pointer buffer) size)
      (replace buffer octets :start1 (- size count) :start2 start :end2 end))))

(defun finish-unknown (message)
  "Make the unknown fields of MESSAGE a simple vector, once it has been read."
  (let ((buffer (%unknown-fields message)))
    (when (and buffer (not (typep buffer 'octets)))
      (setf (%unknown-fields message)
            (replace (make-array (length buffer) :element-type 'octet) buffer)))))

(defun save-unknown (decoder message octets start end)
  "Add OCTETS from START to END to the unknown fields of MESSAGE, which DECODER is
reading."
  (when (typep (%unknown-fields message) 'octets)
    (push message (decoder-growing decoder)))
  (append-unknown message octets start end))

(defun keep-unknown (decoder message number start)
  "Do what DECODER says with the field NUMBER of MESSAGE, which it has just read
and which starts at START."
  (let ((reader (decoder-reader decoder)))
    (ecase (decoder-unknown-fields decoder)
      (:keep
       (save-unknown decoder message (reader-octets reader) start (reader-position reader)))
      (:discard nil)
      (:error (setf (reader-position reader) start)
       (fail reader 'unknown-field :number number)))))

(defun keep-unknown-element (decoder message number start element)
  "Do what DECODER says with ELEMENT, a number in the packed field NUMBER of MESSAGE
that starts at START.  It is kept as a field of its own."
  (if (eq (decoder-unknown-fields decoder) :keep)
      (let ((writer (make-octet-writer)))
        (write-varint writer (unsigned-64 element))
        (write-tag writer number +varint+)
        (save-unknown decoder message (writer-octets writer) (writer-start writer)
                      (length (writer-octets writer))))
      (keep-unknown decoder message number start)))

;;; Values

(defun scalar-wire-type (type)
  "The wire type of a value of the scalar TYPE."
  (ecase type
    ((:int32 :int64 :uint32 :uint64 :sint32 :sint64 :bool) +varint+)
    ((:fixed64 :sfixed64 :double) +fixed64+)
    ((:fixed32 :sfixed32 :float) +fixed32+)
    ((:string :bytes) +length-delimited+)))

(defun value-wire-type (field)
  "The wire type of one value of FIELD, or of an entry if it is a map."
  (or (field-wire-type field)
      (setf (field-wire-type field)
            (if (eq (field-label field) :map)
                +length-delimited+
                (ecase (resolve-field field)
                  (:scalar (scalar-wire-type (field-type field)))
                  (:enum +varint+)
                  (:message (if (field-delimited-p field) +group-start+ +length-delimited+)))))))

(defun read-string-field (decoder verify-p)
  "Read a string.  Returns its octets if this Lisp has no string for them and neither
DECODER nor VERIFY-P asks for that to be an error."
  (let* ((reader (decoder-reader decoder))
         (start (reader-position reader))
         (length (read-length reader)))
    (multiple-value-bind (string problem) (read-string reader length)
      (cond (string)
            ((or verify-p (decoder-strict-utf-8-p decoder))
             (setf (reader-position reader) start)
             (fail reader problem))
            (t (read-octets reader length))))))

(defun read-scalar (decoder type verify-p)
  "Read a value of the scalar TYPE."
  (let ((reader (decoder-reader decoder)))
    (flet ((varint-32 () (ldb (byte 32 0) (read-varint reader))))
      (ecase type
        (:int32 (signed-32 (varint-32)))
        (:int64 (signed-64 (read-varint reader)))
        (:uint32 (varint-32))
        (:uint64 (read-varint reader))
        (:sint32 (zigzag-decode (varint-32)))
        (:sint64 (zigzag-decode (read-varint reader)))
        (:bool (/= 0 (read-varint reader)))
        (:fixed32 (read-fixed reader 4))
        (:fixed64 (read-fixed reader 8))
        (:sfixed32 (signed-32 (read-fixed reader 4)))
        (:sfixed64 (signed-64 (read-fixed reader 8)))
        (:float (bits-single (read-fixed reader 4)))
        (:double (bits-double (read-fixed reader 8)))
        (:string (read-string-field decoder verify-p))
        (:bytes (read-octets reader (read-length reader)))))))

(defun read-submessage (decoder field message)
  "Read a value of FIELD, whose tag was just read, into MESSAGE, and return it."
  (let ((reader (decoder-reader decoder)))
    (cond ((field-delimited-p field)
           (descend reader)
           (read-fields decoder message (field-number field))
           (ascend reader))
          (t (call-within reader (read-length reader)
                          (lambda (reader)
                            (declare (ignore reader))
                            (read-fields decoder message nil)))))
    message))

(defun read-value (decoder field)
  "Read one value of FIELD.  Returns it and T, or a number that its closed enum
doesn't have and NIL."
  (ecase (resolve-field field)
    (:scalar (values (read-scalar decoder (field-type field) (field-verify-p field)) t))
    (:message (values (read-submessage decoder field (new-message decoder (field-referent field))) t))
    (:enum
     (let* ((number (read-scalar decoder :int32 nil))
            (value (number-value (field-referent field) number)))
       (if value (values value t) (values number nil))))))

;;; Fields

(defun packable-field-p (field)
  "True if FIELD holds numbers, which may be packed."
  (and (eq (field-label field) :repeated)
       (let ((wire-type (value-wire-type field)))
         (and (/= wire-type +length-delimited+) (/= wire-type +group-start+)))))

(defun add-value (message field value)
  "Add VALUE at the end of FIELD, which is repeated, in MESSAGE."
  (let ((vector (field-value message field)))
    (unless (and (vectorp vector) (array-has-fill-pointer-p vector) (adjustable-array-p vector))
      (setf vector (make-array (length vector) :adjustable t :fill-pointer t
                                               :initial-contents vector)
            (field-value message field) vector))
    (vector-push-extend value vector (max 4 (length vector)))))

(defun read-repeated (decoder message field start)
  "Read one more value of FIELD, whose tag starts at START, into MESSAGE."
  (multiple-value-bind (value known-p) (read-value decoder field)
    (if known-p
        (add-value message field value)
        (keep-unknown decoder message (field-number field) start))))

(defun read-packed (decoder message field)
  "Read any number of values of FIELD, which are packed, into MESSAGE."
  (let* ((reader (decoder-reader decoder))
         (length (read-length reader))
         (end (reader-end reader)))
    (setf (reader-end reader) (+ (reader-position reader) length))
    (loop until (reader-done-p reader)
          do (let ((start (reader-position reader)))
               (multiple-value-bind (value known-p) (read-value decoder field)
                 (if known-p
                     (add-value message field value)
                     (keep-unknown-element decoder message (field-number field) start value)))))
    (setf (reader-end reader) end)))

(defun read-singular (decoder message field start)
  "Read the value of FIELD, which holds one and whose tag starts at START, into
MESSAGE.  A message is merged into the one that is there."
  (let ((old (and (eq (resolve-field field) :message)
                  (field-bound-p message field)
                  (field-value message field))))
    (if old
        (read-submessage decoder field old)
        (multiple-value-bind (value known-p) (read-value decoder field)
          (cond (known-p
                 (setf (field-value message field) value)
                 (when (field-oneof field)
                   (clear-oneof-siblings message (field-name field))))
                (t (keep-unknown decoder message (field-number field) start)))))))

(defun read-entry (decoder field)
  "Read an entry of the map FIELD.  Returns its key, its value, and T if both are
ones that the map can hold.  What is missing has its type's default."
  (let* ((reader (decoder-reader decoder))
         (value-field (field-value-field field))
         (message-p (eq (resolve-field value-field) :message))
         (key-type (field-key-type field))
         (key (type-default key-type))
         (value (if message-p
                    (new-message decoder (field-referent value-field))
                    (field-default-value value-field)))
         (known-p t))
    (loop until (reader-done-p reader)
          do (let ((start (reader-position reader)))
               (multiple-value-bind (number wire-type) (read-tag reader)
                 (cond ((and (= number 1) (= wire-type (scalar-wire-type key-type)))
                        (setf key (read-scalar decoder key-type (field-verify-p field))))
                       ((not (and (= number 2) (= wire-type (value-wire-type value-field))))
                        (skip-value reader number wire-type)
                        (when (eq (decoder-unknown-fields decoder) :error)
                          (setf (reader-position reader) start)
                          (fail reader 'unknown-field :number number)))
                       (message-p (read-submessage decoder value-field value))
                       (t (multiple-value-setq (value known-p)
                            (read-value decoder value-field)))))))
    ;; A key that isn't UTF-8 comes as octets, which no hash table compares.
    (values key value (and known-p (not (typep key 'octets))))))

(defun read-map-entry (decoder message field start)
  "Read an entry of the map FIELD, whose tag starts at START, into MESSAGE."
  (let ((reader (decoder-reader decoder)))
    (multiple-value-bind (key value known-p)
        (call-within reader (read-length reader)
                     (lambda (reader)
                       (declare (ignore reader))
                       (read-entry decoder field)))
      (if known-p
          (setf (gethash key (field-value message field)) value)
          (keep-unknown decoder message (field-number field) start)))))

;;; MessageSet, an old encoding for messages that have only extensions: each is a
;;; group with field number 1 that holds the extension's number as field 2 and
;;; its message as field 3.

(defun read-set-item (reader)
  "Read the rest of an item of a MessageSet, up to its end.  Returns the number of
the extension, and where its message starts and ends, or NIL for what is
missing.  Only the first of each counts."
  (let ((type-id nil) (start nil) (end nil))
    (descend reader)
    (loop
      (let ((tag-start (reader-position reader)))
        (multiple-value-bind (number wire-type) (read-tag reader)
          (cond ((and (= number 1) (= wire-type +group-end+))
                 (ascend reader)
                 (return (values type-id start end)))
                ((= wire-type +group-end+)
                 (setf (reader-position reader) tag-start)
                 (fail reader 'invalid-tag))
                ((and (= number 2) (= wire-type +varint+) (null type-id))
                 (setf type-id (read-varint reader)))
                ((and (= number 3) (= wire-type +length-delimited+) (null start))
                 (let ((length (read-length reader)))
                   (setf start (reader-position reader)
                         end (+ start length)
                         (reader-position reader) end)))
                (t (skip-value reader number wire-type))))))))

(defun read-set-extension (decoder message start)
  "Read an item of a MessageSet, whose tag starts at START, into MESSAGE."
  (let ((reader (decoder-reader decoder)))
    (multiple-value-bind (type-id value-start value-end) (read-set-item reader)
      (let ((field (and type-id value-start
                        (find-field-numbered (class-of message) type-id)))
            (end (reader-position reader)))
        (cond (field
               (resolve-field field)
               (push (field-name field) (reader-path reader))
               (setf (reader-position reader) value-start)
               (let ((value (or (and (field-bound-p message field) (field-value message field))
                                (new-message decoder (field-referent field)))))
                 (call-within reader (- value-end value-start)
                              (lambda (reader)
                                (declare (ignore reader))
                                (read-fields decoder value nil)))
                 (setf (field-value message field) value
                       (reader-position reader) end))
               (pop (reader-path reader)))
              (t (keep-unknown decoder message (or type-id 1) start)))))))

(defun read-field (decoder message field start wire-type)
  "Read the value of FIELD, whose tag with WIRE-TYPE starts at START, into MESSAGE."
  (cond ((= wire-type (value-wire-type field))
         (ecase (field-label field)
           ((:optional :required) (read-singular decoder message field start))
           (:repeated (read-repeated decoder message field start))
           (:map (read-map-entry decoder message field start))))
        ;; Either form is accepted, whichever the schema asks for.
        ((and (= wire-type +length-delimited+) (packable-field-p field))
         (read-packed decoder message field))
        (t (skip-value (decoder-reader decoder) (field-number field) wire-type)
           (keep-unknown decoder message (field-number field) start))))

(defun read-fields (decoder message group)
  "Read fields into MESSAGE up to the end of the input it is in, or to the end of
the group with the number GROUP, if that isn't NIL."
  (let ((reader (decoder-reader decoder))
        (fields (layout-by-number (class-layout (class-of message))))
        (set-p (message-set-class-p (class-of message)))
        (first-p (null (%unknown-fields message))))
    (loop
      (when (reader-done-p reader)
        (if group
            (fail reader 'truncated-input)
            (return)))
      (let ((start (reader-position reader)))
        (multiple-value-bind (number wire-type) (read-tag reader)
          (when (= wire-type +group-end+)
            (when (eql number group)
              (return))
            (setf (reader-position reader) start)
            (fail reader 'invalid-tag))
          (let ((field (gethash number fields)))
            (cond ((and set-p (= number 1) (= wire-type +group-start+))
                   (read-set-extension decoder message start))
                  (field
                   (push (field-name field) (reader-path reader))
                   (read-field decoder message field start wire-type)
                   (pop (reader-path reader)))
                  (t (skip-value reader number wire-type)
                     (keep-unknown decoder message number start)))))))
    (when first-p
      (finish-unknown message))))

;;; Required fields can come in any of several pieces that merge, so they are
;;; looked for once everything has been read.

(defun map-submessages (function message field)
  "Call FUNCTION with each message that FIELD holds in MESSAGE."
  (let ((value-field (or (field-value-field field) field)))
    (when (and (eq (resolve-field value-field) :message) (field-bound-p message field))
      (let ((value (field-value message field)))
        (ecase (field-label field)
          ((:optional :required) (when value (funcall function value)))
          (:repeated (map nil function value))
          (:map (loop for element being the hash-values of value
                      do (funcall function element))))))))

(defun check-required (reader message)
  "Signal MISSING-FIELD if MESSAGE, which READER, of any format, has read, or a
message inside it lacks a required field."
  (loop for field across (layout-fields (class-layout (class-of message)))
        for name = (field-name field)
        do (when (and (eq (field-label field) :required) (not (field-bound-p message field)))
             (fail reader 'missing-field :name name))
           (push name (reader-path reader))
           (map-submessages (lambda (value) (check-required reader value)) message field)
           (pop (reader-path reader))))

(defun decode-message (class octets &key (start 0) end
                                      (max-size +default-max-size+) (max-depth +default-max-depth+)
                                      (unknown-fields :keep) strict-utf-8 (check-required t))
  "The message of CLASS, a message class or its name, that OCTETS from START to END
encode.  Signals a DECODE-ERROR if they aren't a valid encoding.

MAX-SIZE is the most octets to read, or NIL for no limit, and MAX-DEPTH how
deeply messages may nest.  UNKNOWN-FIELDS says what to do with fields that the
class doesn't have: :KEEP them, :DISCARD them, or signal an :ERROR.  With
STRICT-UTF-8, a string that isn't UTF-8 is an error even where the schema
doesn't ask for that.  Unless CHECK-REQUIRED is NIL, so is a missing required
field."
  (check-type unknown-fields (member :keep :discard :error))
  (let* ((reader (make-octet-reader octets :start start :end end
                                           :max-size max-size :max-depth max-depth))
         (decoder (make-decoder reader unknown-fields strict-utf-8))
         (message (new-message decoder (find-message-class class))))
    (read-fields decoder message nil)
    (mapc #'finish-unknown (decoder-growing decoder))
    (when (and check-required (decoder-required-p decoder))
      (check-required reader message))
    message))
