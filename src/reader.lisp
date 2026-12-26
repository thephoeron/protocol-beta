;;;; src/reader.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.
(in-package #:protocol-beta)

;;; Reading the wire format.  An OCTET-READER walks over a vector of octets
;;; between a position and an end.  Every read is checked against the end, and
;;; every length against what is left, before anything is allocated.  Reading a
;;; nested message narrows the end and counts the depth.

(defconstant +default-max-size+ (* 64 1024 1024)
  "The largest input read unless the caller says otherwise: 64 MiB.")

(defconstant +default-max-depth+ 100
  "How deeply messages may nest unless the caller says otherwise, as in Google's
implementations.")

(defconstant +max-field-number+ (1- (ash 1 29))
  "The largest field number the wire format can hold.")

(deftype wire-type ()
  "The low three bits of a tag that mean something."
  '(integer 0 5))

(defconstant +varint+ 0 "Wire type 0: a variable-length integer.")
(defconstant +fixed64+ 1 "Wire type 1: eight octets.")
(defconstant +length-delimited+ 2 "Wire type 2: a length and that many octets.")
(defconstant +group-start+ 3 "Wire type 3: the start of a group.")
(defconstant +group-end+ 4 "Wire type 4: the end of a group.")
(defconstant +fixed32+ 5 "Wire type 5: four octets.")

(defstruct (message-reader (:conc-name reader-) (:copier nil) (:predicate nil) (:constructor nil))
  "A position in the encoding of a message, and where that ends.  PATH has the names
of the fields being read, innermost first."
  ;; ABCL checks the type of a slot each time it is read, and is slow at types that aren't
  ;; its own.
  (position 0 :type #+abcl fixnum #-abcl index)
  (end 0 :type #+abcl fixnum #-abcl index)
  (depth-left 0 :type (integer 0))
  (max-depth 0 :type (integer 0) :read-only t)
  (path '() :type list))

(defstruct (octet-reader (:include message-reader) (:conc-name reader-) (:copier nil) (:predicate nil)
                         (:constructor %make-octet-reader
                             (octets position end depth-left max-depth)))
  "A reader of the binary format.  Its end is that of the message being read."
  (octets nil :type #+abcl vector #-abcl octets :read-only t))

(defmethod print-object ((reader message-reader) stream)
  "Show where READER is, and not what it reads."
  (print-unreadable-object (reader stream :type t)
    (format stream "~D of ~D" (reader-position reader) (reader-end reader))))

(defgeneric place (reader)
  (:documentation "Where READER is, as arguments for a DECODE-ERROR."))

(defmethod place ((reader octet-reader))
  "Give the index of the octet."
  (list :position (reader-position reader)))

(defun fail (reader type &rest initargs)
  "Signal the DECODE-ERROR of TYPE at READER's position, with INITARGS."
  (apply #'error type
         (append initargs (list :path (reverse (reader-path reader))) (place reader))))

(defun coerce-octets (vector)
  "VECTOR as OCTETS: itself if it is that already, otherwise a copy.
Signals a TYPE-ERROR if it holds anything but octets."
  (if (typep vector 'octets)
      vector
      (let ((octets (make-array (length vector) :element-type 'octet)))
        (dotimes (index (length vector) octets)
          (let ((octet (aref vector index)))
            (check-type octet octet)
            (setf (aref octets index) octet))))))

(defun make-octet-reader (octets &key (start 0) end
                                      (max-size +default-max-size+)
                                      (max-depth +default-max-depth+))
  "A reader of OCTETS from START to END, by default the whole vector.
MAX-SIZE limits how many octets it will read and MAX-DEPTH how deeply messages
may nest; a MAX-SIZE of NIL means no limit.  Signals LIMIT-EXCEEDED at once if
there are too many octets."
  (check-type octets vector)
  (check-type max-size (or null (integer 0)))
  (check-type max-depth (integer 0))
  (let ((end (or end (length octets))))
    (unless (and (integerp start) (integerp end) (<= 0 start end (length octets)))
      (error 'type-error :datum (list start end)
                         :expected-type `(integer 0 ,(length octets))))
    (when (and max-size (> (- end start) max-size))
      (error 'limit-exceeded :kind :size :limit max-size :position start))
    (%make-octet-reader (coerce-octets octets) start end max-depth max-depth)))

(defun reader-done-p (reader)
  "True if READER is at the end of the message it is reading."
  (>= (reader-position reader) (reader-end reader)))

(defun read-varint (reader)
  "Read a variable-length integer: an (UNSIGNED-BYTE 64)."
  ;; Most tags, lengths and enums take one octet.
  (let* ((position (reader-position reader))
         (octet (if (< position (reader-end reader)) (aref (reader-octets reader) position) #x80)))
    (declare (type index position) (type octet octet))
    (cond ((< octet #x80)
           (setf (reader-position reader) (1+ position))
           octet)
          (t (read-long-varint reader)))))

(defun read-long-varint (reader)
  "Read a variable-length integer of any number of octets."
  (let ((octets (reader-octets reader))
        (position (reader-position reader))
        (end (reader-end reader))
        (value 0)
        (shift 0))
    (declare (type octets-variable octets) (type index position end)
             (type (unsigned-byte 64) value) (type (integer 0 63) shift))
    (loop
      (when (>= position end)
        (fail reader 'truncated-input))
      (let ((octet (aref octets position)))
        ;; The tenth octet has room for one bit, and nothing may follow it.
        (when (and (= shift 63) (> octet 1))
          (fail reader 'invalid-varint))
        (setf value (logior value (ash (logand octet #x7F) shift)))
        (incf position)
        (when (< octet #x80)
          (setf (reader-position reader) position)
          (return value))
        (incf shift 7)))))

(defun read-tag (reader)
  "Read a tag.  Returns its field number and wire type.  A tag has 32 bits, so one of
more than five octets is refused even where the rest are zeros."
  (let* ((start (reader-position reader))
         (tag (read-varint reader))
         (number (ash tag -3))
         (wire-type (logand tag 7)))
    (unless (and (<= 1 number +max-field-number+) (typep wire-type 'wire-type)
                 (<= (- (reader-position reader) start) 5))
      (setf (reader-position reader) start)
      (fail reader 'invalid-tag))
    (values number wire-type)))

(defun require-octets (reader count)
  "Signal TRUNCATED-INPUT unless COUNT octets are left in READER's message."
  (when (> count (- (reader-end reader) (reader-position reader)))
    (fail reader 'truncated-input)))

(defun read-fixed (reader size)
  "Read an unsigned little-endian integer of SIZE octets."
  (declare (type (integer 1 8) size))
  (require-octets reader size)
  (let ((octets (reader-octets reader))
        (position (reader-position reader))
        (value 0))
    (declare (type (unsigned-byte 64) value))
    (dotimes (index size)
      (setf value (logior value (ash (aref octets (+ position index)) (* 8 index)))))
    (incf (reader-position reader) size)
    value))

(defun read-length (reader)
  "Read the length of a length-delimited value, and check that much is left."
  (let ((length (read-varint reader)))
    (require-octets reader length)
    length))

(defun read-octets (reader length)
  "Read LENGTH octets as a fresh vector."
  (require-octets reader length)
  (let ((start (reader-position reader)))
    (prog1 (subseq (reader-octets reader) start (+ start length))
      (incf (reader-position reader) length))))

(defun read-string (reader length)
  "Read LENGTH octets of UTF-8 as a string.  If they hold none, returns NIL and the name of
the DECODE-ERROR that says why, and doesn't move."
  (require-octets reader length)
  (let ((start (reader-position reader)))
    (multiple-value-bind (string problem)
        (decode-utf-8 (reader-octets reader) start (+ start length))
      (when string
        (incf (reader-position reader) length))
      (values string problem))))

(defun descend (reader)
  "Count one level of nesting, or signal LIMIT-EXCEEDED if there is none left."
  (when (zerop (reader-depth-left reader))
    (fail reader 'limit-exceeded :kind :depth :limit (reader-max-depth reader)))
  (decf (reader-depth-left reader)))

(defun ascend (reader)
  "Leave a level of nesting that DESCEND entered."
  (incf (reader-depth-left reader)))

(defun call-within (reader length function)
  "Call FUNCTION with READER confined to its next LENGTH octets, one level
deeper.  Signals TRUNCATED-INPUT if fewer are left."
  (require-octets reader length)
  (let ((end (reader-end reader)))
    (descend reader)
    (setf (reader-end reader) (+ (reader-position reader) length))
    (multiple-value-prog1 (funcall function reader)
      (setf (reader-end reader) end)
      (ascend reader))))

(defun skip-value (reader number wire-type)
  "Skip the value of a field whose tag, NUMBER and WIRE-TYPE, was just read.
A group is skipped to its matching end."
  (flet ((skip (count)
           (require-octets reader count)
           (incf (reader-position reader) count)))
    (cond ((= wire-type +varint+) (read-varint reader))
          ((= wire-type +fixed64+) (skip 8))
          ((= wire-type +length-delimited+) (skip (read-varint reader)))
          ((= wire-type +fixed32+) (skip 4))
          ((= wire-type +group-start+) (skip-group reader number))
          (t (fail reader 'invalid-tag))))
  nil)

(defun skip-group (reader number)
  "Skip to the end of group NUMBER, whose start tag was just read."
  (descend reader)
  (loop
    (let ((start (reader-position reader)))
      (multiple-value-bind (inner-number wire-type) (read-tag reader)
        (cond ((/= wire-type +group-end+)
               (skip-value reader inner-number wire-type))
              ((= inner-number number)
               (ascend reader)
               (return))
              (t (setf (reader-position reader) start)
                 (fail reader 'invalid-tag)))))))

;;; Integers from their unsigned forms

(defun signed-64 (value)
  "The 64-bit two's complement integer whose bits are VALUE."
  (declare (type (unsigned-byte 64) value))
  (if (logbitp 63 value) (- value (ash 1 64)) value))

(defun zigzag-decode (value)
  "The signed integer whose zigzag form is VALUE."
  (logxor (ash value -1) (- (logand value 1))))
