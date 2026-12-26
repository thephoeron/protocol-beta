;;;; src/writer.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.
(in-package #:protocol-beta)

;;; Writing the wire format, backwards.  A nested message is preceded by its
;;; length, which is known only once the message is written.  An OCTET-WRITER
;;; therefore fills its buffer from the end: the contents first, then their
;;; length, then the tag.  Nothing is measured twice.

(defstruct (message-writer (:conc-name writer-) (:copier nil) (:predicate nil) (:constructor nil))
  "What writing a message in any format keeps track of.  PATH has the names of the
fields being written, innermost first."
  (max-depth 0 :type (integer 0) :read-only t)
  (depth-left 0 :type (integer 0))
  (path '() :type list))

(defstruct (octet-writer (:include message-writer) (:conc-name writer-) (:copier nil) (:predicate nil)
                         (:constructor %make-octet-writer (max-size max-depth depth-left)))
  "A buffer that is filled from its end towards its start."
  ;; As in MESSAGE-READER, other types for ABCL
  (octets (make-array 256 :element-type 'octet) :type #+abcl vector #-abcl octets)
  (start 256 :type #+abcl fixnum #-abcl index)
  (max-size nil :type (or null (integer 0)) :read-only t))

(defmethod print-object ((writer octet-writer) stream)
  "Show how much WRITER has written, and not the octets."
  (print-unreadable-object (writer stream :type t)
    (format stream "~D octets" (writer-size writer))))

(defun make-octet-writer (&key max-size (max-depth +default-max-depth+))
  "An empty writer that refuses to write more than MAX-SIZE octets, if given,
or messages nested deeper than MAX-DEPTH."
  (check-type max-size (or null (integer 0)))
  (check-type max-depth (integer 0))
  (%make-octet-writer max-size max-depth max-depth))

(defun writer-size (writer)
  "How many octets WRITER has written."
  (- (length (writer-octets writer)) (writer-start writer)))

(defun fail-writing (writer value reason)
  "Signal an ENCODE-ERROR: VALUE can't be written, for REASON."
  (error 'encode-error :value value :reason reason
                       :path (reverse (writer-path writer))))

(defun make-room (writer count)
  "Move WRITER's start COUNT octets back, growing its buffer if it has to.
Returns the new start."
  (declare (type index count))
  (let ((max-size (writer-max-size writer))
        (start (writer-start writer)))
    (when (and max-size (> (+ (writer-size writer) count) max-size))
      (fail-writing writer (+ (writer-size writer) count)
                    (format nil "the message is larger than the limit of ~D octets" max-size)))
    (when (> count start)
      (grow-buffer writer count)
      (setf start (writer-start writer)))
    (setf (writer-start writer) (- start count))))

(defun grow-buffer (writer count)
  "Give WRITER a longer buffer, with room for COUNT more octets in front of what it has."
  (let* ((size (writer-size writer))
         (old (writer-octets writer))
         (capacity (max (+ size count) (* 2 (length old))))
         (new (make-array capacity :element-type 'octet))
         (start (- capacity size)))
    (replace new old :start1 start :start2 (writer-start writer))
    (setf (writer-octets writer) new
          (writer-start writer) start)))

(defun writer-result (writer)
  "Everything WRITER has written, as a fresh vector."
  (subseq (writer-octets writer) (writer-start writer)))

(defun varint-size (value)
  "How many octets VALUE, an (UNSIGNED-BYTE 64), takes as a varint."
  (max 1 (ceiling (integer-length value) 7)))

(defun write-varint (writer value)
  "Write VALUE, an (UNSIGNED-BYTE 64), as a variable-length integer."
  (declare (type (unsigned-byte 64) value))
  (let* ((size (if (< value #x80) 1 (varint-size value)))
         (start (make-room writer size))
         (last (+ start size -1))
         (octets (writer-octets writer)))
    (declare (type index start last) (type octets-variable octets))
    (loop for index of-type index from start below last
          do (setf (aref octets index) (logior #x80 (logand value #x7F))
                   value (ash value -7)))
    (setf (aref octets last) value)))

(defun write-tag (writer number wire-type)
  "Write the tag of field NUMBER with WIRE-TYPE."
  (write-varint writer (logior (ash number 3) wire-type)))

(defun write-fixed (writer value size)
  "Write VALUE, an unsigned integer, as SIZE little-endian octets."
  (let* ((start (make-room writer size))
         (octets (writer-octets writer)))
    (dotimes (index size)
      (setf (aref octets (+ start index)) (ldb (byte 8 (* 8 index)) value)))))

(defun write-octets (writer octets)
  "Write the vector OCTETS as it is."
  (declare (type octets-variable octets))
  (let ((start (make-room writer (length octets))))
    (replace (writer-octets writer) octets :start1 start)))

(defun write-code-point (writer code)
  "Write the code point CODE as UTF-8."
  (let* ((size (cond ((< code #x80) 1) ((< code #x800) 2) ((< code #x10000) 3) (t 4)))
         (start (make-room writer size))
         (octets (writer-octets writer)))
    (flet ((continuation (offset shift)
             (setf (aref octets (+ start offset))
                   (logior #x80 (ldb (byte 6 shift) code)))))
      (setf (aref octets start)
            (ecase size
              (1 code)
              (2 (logior #xC0 (ash code -6)))
              (3 (logior #xE0 (ash code -12)))
              (4 (logior #xF0 (ash code -18)))))
      (loop for offset from 1 below size
            do (continuation offset (* 6 (- size offset 1)))))))

(defun write-utf-8 (writer string)
  "Write STRING as UTF-8.  Signals ENCODE-ERROR for a surrogate on its own."
  (declare (type string string))
  (let ((end (length string)))
    (loop while (plusp end)
          do (multiple-value-bind (code start) (code-point-before string end)
               (unless code
                 (fail-writing writer (char string (1- end))
                               "a string holds half of a surrogate pair"))
               (write-code-point writer code)
               (setf end start)))))

(defun call-with-length (writer function)
  "Call FUNCTION, which writes to WRITER, then write how many octets it wrote."
  (let ((before (writer-size writer)))
    (funcall function writer)
    (write-varint writer (- (writer-size writer) before))))

(defun call-nested (writer function)
  "Call FUNCTION, which writes to WRITER, one level deeper.  Signals an
ENCODE-ERROR if that is too deep."
  (when (zerop (writer-depth-left writer))
    (fail-writing writer (writer-max-depth writer)
                  "messages are nested deeper than the limit, or contain themselves"))
  (decf (writer-depth-left writer))
  (funcall function writer)
  (incf (writer-depth-left writer)))

(defun call-measured (writer function)
  "Call FUNCTION one level deeper, then write how many octets it wrote."
  (call-with-length writer (lambda (writer) (call-nested writer function))))

;;; Integers to their unsigned forms

(defun unsigned-64 (value)
  "VALUE, a signed 64-bit integer, as its two's complement bits."
  (ldb (byte 64 0) value))

(defun zigzag-encode (value)
  "VALUE, a signed 64-bit integer, in zigzag form."
  (if (minusp value) (1- (* -2 value)) (* 2 value)))
