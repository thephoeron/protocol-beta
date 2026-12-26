;;;; src/text-reader.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; What reading JSON and the text format have in common: a position in a string,
;;; the characters there, and errors that say which line and column it is.

(defstruct (value-reader (:include message-reader) (:conc-name reader-) (:copier nil) (:predicate nil)
                         (:constructor nil))
  "The options for reading JSON and the text format."
  (unknown-fields :error :type (member :error :discard) :read-only t)
  (check-required-p t :read-only t))

(defstruct (text-reader (:include value-reader) (:conc-name reader-) (:copier nil) (:predicate nil)
                        (:constructor %make-text-reader
                            (text end depth-left max-depth unknown-fields check-required-p)))
  "A reader of text."
  (text "" :type simple-string :read-only t))

(defmethod place ((reader text-reader))
  "Count the lines up to where READER is."
  (let* ((text (reader-text reader))
         (position (reader-position reader))
         (line-end (position #\Newline text :end position :from-end t)))
    (list :position position
          :line (1+ (count #\Newline text :end position))
          :column (- position (or line-end -1)))))

(defun fail-text (reader control &rest arguments)
  "Signal INVALID-TEXT where READER is.  CONTROL and ARGUMENTS say why."
  (fail reader 'invalid-text :reason (apply #'format nil control arguments)))

(defun fail-text-at (reader position control &rest arguments)
  "Signal INVALID-TEXT at POSITION, where something that READER has read starts."
  (setf (reader-position reader) position)
  (apply #'fail-text reader control arguments))

(defun make-text-reader (text &key (max-size +default-max-size+) (max-depth +default-max-depth+)
                                   (unknown-fields :error) (check-required t))
  "A reader of TEXT, a string or its octets in UTF-8.  MAX-SIZE limits how long that
may be, or is NIL, and MAX-DEPTH how deeply values may nest.  UNKNOWN-FIELDS and
CHECK-REQUIRED are as for DECODE-JSON."
  (check-type text vector)
  (check-type max-size (or null (integer 0)))
  (check-type max-depth (integer 0))
  (check-type unknown-fields (member :error :discard))
  (when (and max-size (> (length text) max-size))
    (error 'limit-exceeded :kind :size :limit max-size :position 0 :line 1 :column 1))
  (let ((string (if (stringp text)
                    (coerce text 'simple-string)
                    (let ((octets (coerce-octets text)))
                      (multiple-value-bind (string problem position)
                          (decode-utf-8 octets 0 (length octets))
                        (or string (error problem :position position)))))))
    (%make-text-reader string (length string) max-depth max-depth unknown-fields check-required)))

(defun next-char (reader)
  "The character READER is at, or NIL at the end."
  (let ((position (reader-position reader)))
    (and (< position (reader-end reader))
         (char (reader-text reader) position))))

(defun next-char-p (reader char)
  "True if READER is at CHAR."
  (eql (next-char reader) char))

(defun take-char (reader)
  "Step over the character READER is at, and return it, or NIL at the end."
  (let ((char (next-char reader)))
    (when char
      (incf (reader-position reader)))
    char))

(defun take-char-p (reader char)
  "Step over CHAR and return true, if READER is at it."
  (when (next-char-p reader char)
    (incf (reader-position reader))
    t))

(defun char-text (char)
  "CHAR, or NIL for the end, as an error message shows it."
  (cond ((null char) "the end")
        ((and (graphic-char-p char) (< (char-code char) 127)) (format nil "\"~A\"" char))
        (t (format nil "the character U+~4,'0X" (char-code char)))))

(defun expect-char (reader char)
  "Step over CHAR, or signal INVALID-TEXT if READER isn't at it."
  (unless (take-char-p reader char)
    (fail-text reader "Expected \"~A\" but found ~A" char (char-text (next-char reader)))))

(defun hexadecimal-weight (char)
  "The value of CHAR as a hexadecimal digit, or NIL.  Some Lisps count the digits of
other scripts in DIGIT-CHAR-P."
  (and char
       (< (char-code char) 128)
       (digit-char-p char 16)))

(defun check-characters (reader string)
  "STRING, which READER has read.  Signals INVALID-TEXT if it holds a surrogate."
  (when (find-if #'surrogate-p string)
    (fail-text reader "This string holds half of a surrogate pair"))
  string)

(defun write-code (reader code stream)
  "Write the character with the code point CODE, which READER has read, to STREAM.  Signals
UNSUPPORTED-CHARACTER if this Lisp has no such character."
  (unless (< code char-code-limit)
    (fail reader 'unsupported-character))
  (write-char (code-char code) stream))

;;; Numbers

(defun digits-end (text start end)
  "Where the ASCII digits that START is at end in TEXT."
  (or (position-if-not #'ascii-digit-p text :start start :end end) end))

(defun decimal-value (text whole whole-end fraction fraction-end exponent exponent-end)
  "The number whose digits before the point, after it, and in the exponent after its sign
or not, are at these places in TEXT.  There may be none before the point or after it,
and EXPONENT is NIL if there is no exponent.  Returns a rational, or :INFINITY for one
far too large."
  (flet ((digits (start end)
           (if (= start end) 0 (parse-integer text :start start :end end))))
    (decimal-rational (+ (* (digits whole whole-end) (expt 10 (- fraction-end fraction)))
                         (digits fraction fraction-end))
                      (- (if exponent
                             ;; Nothing beyond a few thousand makes a difference.
                             (max -1000000 (min 1000000 (digits exponent exponent-end)))
                             0)
                         (- fraction-end fraction)))))

(defun negated (value)
  "VALUE, zero or more or :INFINITY, with a minus sign."
  (cond ((eq value :infinity) :-infinity)
        ((eql value 0) :-zero)
        (t (- value))))

;;; Setting fields

(defun packed-octets (reader message)
  "MESSAGE, which READER has read as the content of an Any, as octets."
  (when (reader-check-required-p reader)
    (check-required reader message))
  ;; A Struct nests three deep for each object of JSON.
  (encode-message message :check-required nil :max-depth (* 4 (1+ (reader-max-depth reader)))))

(defun mark-seen (reader seen field)
  "Note in SEEN, a hash table, that FIELD has a value.  Signals INVALID-TEXT if it, or
another member of its oneof, has one already."
  (let ((key (or (field-oneof field) field)))
    (when (gethash key seen)
      (fail-text reader "The field ~A~:[~; or another member of its oneof~] has a value already"
                 (field-schema-name field) (field-oneof field)))
    (setf (gethash key seen) t)))

(defun number-as (reader type value)
  "VALUE, a rational, :INFINITY, :-INFINITY, :NAN or :-ZERO, as the scalar TYPE, a
number.  Signals INVALID-TEXT if it can't hold it."
  (flet ((refuse ()
           (fail-text reader "This number is out of range for the type ~(~A~)" type)))
    (case type
      ((:float :double)
       (let ((bits (if (eq type :float) (single-bits value) (double-bits value))))
         (cond ((null bits) (refuse))
               ((eq type :float) (bits-single bits))
               (t (bits-double bits)))))
      (t (let ((value (if (eq value :-zero) 0 value)))
           (cond ((rationalp value)
                  (unless (integerp value)
                    (fail-text reader "The type ~(~A~) needs an integer" type))
                  (if (integer-fits-p value type) value (refuse)))
                 (t (refuse))))))))
