;;;; src/encoder.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; From messages to octets.  The writer works backwards, so a message is written
;;; from its last field to its first, and a repeated field from its last value.
;;; What comes out is in order of field number, with the keys of maps sorted and
;;; the unknown fields last: the same message gives the same octets on every
;;; Lisp.

(defun fail-value (writer value expected)
  "Signal an ENCODE-ERROR: VALUE is not EXPECTED, a phrase."
  (fail-writing writer value (format nil "the field needs ~A" expected)))

(defun integer-fits-p (value type)
  "True if VALUE is an integer that the scalar TYPE can hold."
  (ecase type
    ((:int32 :sint32 :sfixed32) (typep value '(signed-byte 32)))
    ((:int64 :sint64 :sfixed64) (typep value '(signed-byte 64)))
    ((:uint32 :fixed32) (typep value '(unsigned-byte 32)))
    ((:uint64 :fixed64) (typep value '(unsigned-byte 64)))))

(defun check-integer (writer value type)
  "Signal an ENCODE-ERROR unless VALUE is an integer that the scalar TYPE can hold."
  (unless (integer-fits-p value type)
    (fail-value writer value
                (format nil "~:[an unsigned~;a signed~] integer of ~D bits"
                        (member type '(:int32 :int64 :sint32 :sint64 :sfixed32 :sfixed64))
                        (if (member type '(:int32 :uint32 :sint32 :fixed32 :sfixed32)) 32 64)))))

(defun write-integer (writer value type)
  "Write VALUE, an integer of the scalar TYPE."
  (check-integer writer value type)
  (ecase type
    ((:int32 :int64 :uint32 :uint64) (write-varint writer (unsigned-64 value)))
    ((:sint32 :sint64) (write-varint writer (zigzag-encode value)))
    ((:fixed32 :sfixed32) (write-fixed writer (ldb (byte 32 0) value) 4))
    ((:fixed64 :sfixed64) (write-fixed writer (unsigned-64 value) 8))))

(defun real-bits (writer value type)
  "The bits of VALUE, a number or a FLOAT-SENTINEL, as a :FLOAT or a :DOUBLE.  Signals
an ENCODE-ERROR if it has none."
  (unless (typep value '(or real float-sentinel))
    (fail-value writer value "a real number, :INFINITY, :-INFINITY, :NAN or :-ZERO"))
  (or (if (eq type :float) (single-bits value) (double-bits value))
      (fail-value writer value "a number that isn't too large for its type")))

(defun write-real (writer value type)
  "Write VALUE, a number or a FLOAT-SENTINEL, as a :FLOAT or a :DOUBLE."
  (write-fixed writer (real-bits writer value type) (if (eq type :float) 4 8)))

(defun octets-p (value)
  "True if VALUE is a vector that holds only octets."
  (or (typep value 'octets)
      (and (vectorp value) (every (lambda (element) (typep element 'octet)) value))))

(defun check-boolean (writer value)
  "Signal an ENCODE-ERROR unless VALUE is T or NIL."
  (unless (member value '(t nil))
    (fail-value writer value "T or NIL")))

(defun check-octets (writer value)
  "Signal an ENCODE-ERROR unless VALUE is a vector of octets."
  (unless (octets-p value)
    (fail-value writer value "a vector of octets")))

(defun write-bytes (writer value)
  "Write the octets in VALUE, and how many there are."
  (write-octets writer (coerce-octets value))
  (write-varint writer (length value)))

(defun write-scalar (writer value type verify-p)
  "Write VALUE, which has the scalar TYPE.  A string may be given as octets, as a
decoder does with one that isn't UTF-8, unless VERIFY-P."
  (case type
    (:bool
     (check-boolean writer value)
     (write-varint writer (if value 1 0)))
    ((:float :double) (write-real writer value type))
    (:string
     (cond ((stringp value) (call-with-length writer (lambda (writer) (write-utf-8 writer value))))
           ((and (not verify-p) (octets-p value)) (write-bytes writer value))
           (t (fail-value writer value "a string"))))
    (:bytes
     (check-octets writer value)
     (write-bytes writer value))
    (t (write-integer writer value type))))

(defun scalar-default (type default &optional verify-p)
  "What a field of the scalar TYPE reads as if DEFAULT was given as its default: what
decoding the encoding of that would give.  Signals an ENCODE-ERROR if it has
none, as octets for a string have if VERIFY-P."
  (write-scalar (make-octet-writer) default type verify-p)
  (case type
    (:float (bits-single (single-bits default)))
    (:double (bits-double (double-bits default)))
    (:bytes (coerce-octets default))
    (t default)))

(defun check-submessage (writer value field)
  "Signal an ENCODE-ERROR unless VALUE is a message that FIELD can hold."
  (unless (typep value (field-referent field))
    (fail-value writer value (format nil "a message of the class ~S" (field-type field)))))

(defun checked-enum-number (writer value field)
  "The number of VALUE in the enum of FIELD.  Signals an ENCODE-ERROR if it has none."
  (or (value-number (field-referent field) value)
      (fail-value writer value (format nil "a value of the enum ~S" (field-type field)))))

(defun write-submessage (writer value field check-p)
  "Write VALUE, a message, as FIELD says.  CHECK-P is as for WRITE-FIELDS."
  (check-submessage writer value field)
  (cond ((field-delimited-p field)
         (write-tag writer (field-number field) +group-end+)
         (call-nested writer (lambda (writer) (write-fields writer value check-p))))
        (t (call-measured writer (lambda (writer) (write-fields writer value check-p))))))

(defun write-value (writer value field check-p)
  "Write VALUE, one value of FIELD, without its tag."
  (ecase (resolve-field field)
    (:scalar (write-scalar writer value (field-type field) (field-verify-p field)))
    (:message (write-submessage writer value field check-p))
    (:enum (write-varint writer (unsigned-64 (checked-enum-number writer value field))))))

(defun write-tagged (writer value field check-p)
  "Write VALUE, one value of FIELD, with its tag."
  (write-value writer value field check-p)
  (write-tag writer (field-number field) (value-wire-type field)))

(defun check-values (writer values)
  "Signal an ENCODE-ERROR unless VALUES can be those of a repeated field."
  (unless (and (typep values 'sequence) (not (stringp values)))
    (fail-value writer values "a sequence of values")))

(defun write-repeated (writer values field check-p)
  "Write VALUES, a sequence, as FIELD says."
  (check-values writer values)
  (let ((vector (coerce values 'vector)))
    (flet ((write-all (function)
             (loop for index from (1- (length vector)) downto 0
                   do (funcall function writer (aref vector index) field check-p))))
      (cond ((and (field-packed-p field) (packable-field-p field))
             (call-with-length writer (lambda (writer)
                                        (declare (ignore writer))
                                        (write-all #'write-value)))
             (write-tag writer (field-number field) +length-delimited+))
            (t (write-all #'write-tagged))))))

(defun key-before-p (first second)
  "True if FIRST comes before SECOND, another of the keys of a map: numbers by size,
strings by the numbers of their characters, and false before true."
  (cond ((and (realp first) (realp second)) (< first second))
        ((and (stringp first) (stringp second))
         (octets-before-p (string-octets first) (string-octets second)))
        (t (null first))))

(defun string-octets (string)
  "STRING as UTF-8."
  (let ((writer (make-octet-writer)))
    (write-utf-8 writer string)
    (writer-result writer)))

(defun octets-before-p (first second)
  "True if the octets FIRST come before SECOND in order."
  (let ((mismatch (mismatch first second)))
    (and mismatch
         (< mismatch (length second))
         (or (= mismatch (length first))
             (< (aref first mismatch) (aref second mismatch))))))

(defun sorted-keys (writer table)
  "The keys of TABLE, the value of a map, in order.  Signals an ENCODE-ERROR if it
isn't a hash table."
  (unless (hash-table-p table)
    (fail-value writer table "a hash table"))
  (sort (loop for key being the hash-keys of table
              collect key)
        #'key-before-p))

(defun write-map (writer table field check-p)
  "Write TABLE, a hash table, as the map FIELD."
  (let ((value-field (field-value-field field))
        (key-type (field-key-type field)))
    (dolist (key (nreverse (sorted-keys writer table)))
      (call-measured writer
                     (lambda (writer)
                       (write-tagged writer (gethash key table) value-field check-p)
                       (write-scalar writer key key-type (field-verify-p field))
                       (write-tag writer 1 (scalar-wire-type key-type))))
      (write-tag writer (field-number field) +length-delimited+))))

(defun write-set-item (writer value field check-p)
  "Write VALUE, a message, as an item of a MessageSet for the extension FIELD."
  (write-tag writer 1 +group-end+)
  (call-nested writer (lambda (writer)
                        (write-value writer value field check-p)
                        (write-tag writer 3 +length-delimited+)
                        (write-varint writer (field-number field))
                        (write-tag writer 2 +varint+)))
  (write-tag writer 1 +group-start+))

(defun write-field (writer value field check-p)
  "Write VALUE, all that a message has for FIELD."
  (ecase (field-label field)
    ((:optional :required) (write-tagged writer value field check-p))
    (:repeated (write-repeated writer value field check-p))
    (:map (write-map writer value field check-p))))

(defun map-set-fields (function writer message check-p &key from-end)
  "Call FUNCTION with the value of each field that is set in MESSAGE and the FIELD, in
order of field number, or with FROM-END in the reverse of it.  WRITER's path has the
name of the field meanwhile.  Signals an ENCODE-ERROR if two members of a oneof are
set or, with CHECK-P, a required field isn't."
  (let ((oneofs '())
        (fields (layout-fields (class-layout (class-of message)))))
    (flet ((visit (field)
             (let* ((oneof (field-oneof field))
                    (bound-p (field-bound-p message field))
                    (value (and bound-p (field-value message field))))
               (cond ((and bound-p (present-p field value))
                      (push (field-name field) (writer-path writer))
                      (when oneof
                        (when (member oneof oneofs)
                          (fail-writing writer value
                                        (format nil "another member of the oneof ~S is set too" oneof)))
                        (push oneof oneofs))
                      (funcall function value field)
                      (pop (writer-path writer)))
                     ((and check-p (eq (field-label field) :required))
                      (push (field-name field) (writer-path writer))
                      (fail-writing writer nil "a required field isn't set"))))))
      (if from-end
          (loop for index from (1- (length fields)) downto 0
                do (visit (aref fields index)))
          (map nil #'visit fields)))))

(defun write-fields (writer message check-p)
  "Write the fields of MESSAGE.  With CHECK-P, signals an ENCODE-ERROR if a
required one isn't set."
  (let ((write (if (message-set-class-p (class-of message)) #'write-set-item #'write-field)))
    (when (%unknown-fields message)
      (write-octets writer (%unknown-fields message)))
    (map-set-fields (lambda (value field) (funcall write writer value field check-p))
                    writer message check-p :from-end t)))

(defun encode-message (message &key max-size (max-depth +default-max-depth+) (check-required t))
  "MESSAGE as a fresh vector of octets.  Signals an ENCODE-ERROR if it holds a value
that its field can't, more than MAX-SIZE octets if that isn't NIL, messages
nested deeper than MAX-DEPTH, or, unless CHECK-REQUIRED is NIL, lacks a required
field."
  (message-class-of message)
  (let ((writer (make-octet-writer :max-size max-size :max-depth max-depth)))
    (write-fields writer message check-required)
    (writer-result writer)))
