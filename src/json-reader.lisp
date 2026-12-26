;;;; src/json-reader.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; JSON is read by shasht.  An object becomes a list of pairs, so that a name that
;;; comes twice can be seen, an array a vector, a number a rational, and true, false
;;; and null keywords.

;;; Checks before shasht reads a text.  It takes time that grows with the square of a
;;; number's length, it makes an integer of 10 to any exponent, and depending on the
;;; Lisp it takes digits of other scripts, or makes a character of half a surrogate pair.

(defconstant +max-exponent-digits+ 3
  "How many digits the exponent of a number may have in JSON.")

(defun check-json-escape (reader position)
  "Where the escape sequence at POSITION ends.  Signals a DECODE-ERROR for a \\u that
shasht may misread; it checks the other ones itself."
  (flet ((code (start)
           (loop for index from start below (+ start 4)
                 for weight = (and (< index (reader-end reader))
                                   (hexadecimal-weight (char (reader-text reader) index)))
                 unless weight
                   do (fail-text-at reader index "\"\\u\" needs four hexadecimal digits")
                 sum (ash weight (* 4 (- start index -3)))))
         (escape-p (start)
           (eql (mismatch "\\u" (reader-text reader) :start2 start :end2 (reader-end reader)) 2)))
    (cond ((not (escape-p position)) (+ position 2))
          ((not (<= #xD800 (code (+ position 2)) #xDFFF)) (+ position 6))
          ((not (and (< (code (+ position 2)) #xDC00)
                     (escape-p (+ position 6))
                     (<= #xDC00 (code (+ position 8)) #xDFFF)))
           (fail-text-at reader position "This is half of a surrogate pair"))
          ((< char-code-limit #x10FFFF)
           (setf (reader-position reader) position)
           (fail reader 'unsupported-character))
          (t (+ position 12)))))

(defun check-json-number (reader position)
  "Where the digits at POSITION end.  Signals INVALID-TEXT if there are too many, in the
number or in an exponent after them, not counting the zeros that an exponent starts with."
  (let* ((text (reader-text reader))
         (end (digits-end text position (reader-end reader)))
         (exponent (and (< end (reader-end reader))
                        (char-equal (char text end) #\e)
                        (position-if-not (lambda (char) (find char "+-0")) text :start (1+ end)))))
    (when (or (> (- end position) +max-number-length+)
              (and exponent
                   (> (- (digits-end text exponent (reader-end reader)) exponent)
                      +max-exponent-digits+)))
      (fail-text-at reader position "This number has too many digits"))
    end))

(defun check-json (reader)
  "Signal a DECODE-ERROR if READER's text has something that shasht would misread."
  (let ((surrogate (position-if #'surrogate-p (reader-text reader))))
    (when surrogate
      (fail-text-at reader surrogate "This string holds half of a surrogate pair")))
  (loop with text = (reader-text reader)
        with end = (reader-end reader)
        with position = 0
        with quoted-p = nil
        while (< position end)
        do (let ((char (char text position)))
             (cond ((char= char #\\) (setf position (check-json-escape reader position)))
                   ((char= char #\") (setf quoted-p (not quoted-p)) (incf position))
                   (quoted-p (incf position))
                   ((ascii-digit-p char) (setf position (check-json-number reader position)))
                   ((< (char-code char) 128) (incf position))
                   (t (fail-text-at reader position "Only a string can hold ~A" (char-text char)))))))

;;; Reading

(defun step-to-error (reader stream condition)
  "Move READER to where STREAM, which shasht was reading its text from, was when it
signalled CONDITION: at the character that CONDITION is about, or at the end."
  (let ((left (loop while (read-char stream nil)
                    count t))
        ;; At the end, shasht leaves the character out.
        (char (and (typep condition 'shasht:shasht-invalid-char)
                   (ignore-errors (shasht:shasht-invalid-char-char condition)))))
    (setf (reader-position reader)
          (- (reader-end reader) left (if (or char (plusp left)) 1 0)))))

(defun read-json (reader)
  "The value that READER's text is."
  (check-json reader)
  (let ((stream (make-string-input-stream (reader-text reader))))
    (handler-case
        (shasht:read-json* :stream stream :single-value t :eof-error t
                           :true-value :true :false-value :false :null-value :null
                           :array-format :vector :object-format :alist :float-format 'rational
                           :length nil :level (reader-max-depth reader))
      (shasht:shasht-read-level-exceeded (condition)
        (step-to-error reader stream condition)
        (fail reader 'limit-exceeded :kind :depth :limit (reader-max-depth reader)))
      ;; On some Lisps a text that ends too soon is an error of another type.
      (error (condition)
        (step-to-error reader stream condition)
        (fail-text reader "This isn't JSON: found ~A" (char-text (next-char reader)))))))

;;; Values that have been read

(defstruct (json-reader (:include value-reader) (:conc-name reader-) (:copier nil) (:predicate nil)
                        (:constructor make-json-reader (max-depth unknown-fields check-required-p)))
  "The options for making a message of JSON that has been read.")

(defmethod place ((reader json-reader))
  "Say that the place isn't known: shasht doesn't say where a value stood."
  (list :position nil))

(defun json-kind-name (value)
  "What VALUE, any value of JSON, is, for an error message."
  (typecase value
    (string "a string")
    (vector "an array")
    (rational "a number")
    (list "an object")
    (t (string-downcase value))))

(defun expect-json (reader value type what)
  "VALUE, if it is of TYPE.  Otherwise signals INVALID-TEXT, which says that WHAT was
expected."
  (unless (typep value type)
    (fail-text reader "Expected ~A but found ~A" what (json-kind-name value)))
  value)

(defun json-string (reader value)
  "VALUE, a string, as a simple one."
  (coerce (expect-json reader value 'string "a string") 'simple-string))

(defun number-in (string)
  "The number that STRING holds from its start to its end as JSON, or NIL."
  (let ((end (length string)))
    (when (and (plusp end)
               (or (ascii-digit-p (char string 0)) (char= (char string 0) #\-))
               (ascii-digit-p (char string (1- end))))
      (handler-case (read-json (make-text-reader string :max-size nil :max-depth 0))
        (decode-error () nil)))))

(defun json-number (reader value)
  "The number that VALUE is, or holds if it is a string."
  (if (stringp value)
      (or (number-in value) (fail-text reader "This string doesn't hold a number"))
      (expect-json reader value 'rational "a number")))
