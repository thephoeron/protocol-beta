;;;; src/json-reader.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; JSON as RFC 8259 has it, and nothing else: no comments, no trailing commas, no
;;; other quotes.  Values are read straight into what a field needs, so there is
;;; no tree of them in between.

(defun skip-blanks (reader)
  "Step over white space, and return the character after it, or NIL at the end."
  (loop for char = (next-char reader)
        while (and char (member (char-code char) '(32 9 10 13)))
        do (incf (reader-position reader)))
  (next-char reader))

(defun expect-json-end (reader)
  "Signal INVALID-TEXT unless READER has only white space left."
  (when (skip-blanks reader)
    (fail-text reader "There is ~A after the value" (char-text (next-char reader)))))

(defun expect-word (reader word)
  "Step over WORD, or signal INVALID-TEXT if READER isn't at it."
  (let ((end (+ (reader-position reader) (length word))))
    (unless (and (<= end (reader-end reader))
                 (string= word (reader-text reader) :start2 (reader-position reader) :end2 end))
      (fail-text reader "Expected a value but found ~A" (char-text (next-char reader))))
    (setf (reader-position reader) end)))

;;; Strings

(defun read-hexadecimal (reader)
  "Step over the four digits of a \\u escape, and return their value."
  (loop with value = 0
        repeat 4
        do (let ((weight (hexadecimal-weight (next-char reader))))
             (unless weight
               (fail-text reader "\"\\u\" needs four hexadecimal digits"))
             (setf value (+ (* 16 value) weight))
             (take-char reader))
        finally (return value)))

(defun read-json-escape (reader stream)
  "Step over what follows a backslash, and write what it stands for to STREAM."
  (let* ((char (take-char reader))
         (plain (assoc char '((#\" . 34) (#\\ . 92) (#\/ . 47) (#\b . 8) (#\f . 12)
                              (#\n . 10) (#\r . 13) (#\t . 9)))))
    (cond (plain (write-char (code-char (rest plain)) stream))
          ((eql char #\u)
           (let ((code (read-hexadecimal reader)))
             (cond ((not (<= #xD800 code #xDFFF)) (write-code code stream))
                   ((and (< code #xDC00) (take-char-p reader #\\) (take-char-p reader #\u))
                    (let ((low (read-hexadecimal reader)))
                      (unless (<= #xDC00 low #xDFFF)
                        (fail-text reader "This is half of a surrogate pair"))
                      (write-code (+ #x10000 (ash (- code #xD800) 10) (- low #xDC00)) stream)))
                   (t (fail-text reader "This is half of a surrogate pair")))))
          (t (when char
               (decf (reader-position reader)))
             (fail-text reader "Expected an escape sequence but found ~A" (char-text char))))))

(defun plain-end (text start end)
  "The index of the first character of TEXT from START to END that isn't just itself in a
string, or END."
  (declare (type simple-string text) (type index start end))
  (loop for index of-type index from start below end
        for char = (char text index)
        until (or (char= char #\") (char= char #\\) (< (char-code char) 32))
        finally (return index)))

(defun read-json-string (reader)
  "Step over a string, and return what it stands for."
  (skip-blanks reader)
  (unless (take-char-p reader #\")
    (fail-text reader "Expected a string but found ~A" (char-text (next-char reader))))
  (let ((start (reader-position reader)) (stream nil))
    (flet ((flush ()
             (write-string (reader-text reader) stream :start start :end (reader-position reader))))
      (loop
        (setf (reader-position reader)
              (plain-end (reader-text reader) (reader-position reader) (reader-end reader)))
        (let ((char (next-char reader)))
          (cond ((null char)
                 (fail-text reader "This string has no end"))
                ((char= char #\")
                 (let ((string (cond (stream (flush)
                                             (get-output-stream-string stream))
                                     (t (subseq (reader-text reader) start (reader-position reader))))))
                   (unless (whole-surrogates-p string)
                     (fail-text reader "This string holds half of a surrogate pair"))
                   (take-char reader)
                   (return string)))
                ((char= char #\\)
                 (unless stream
                   (setf stream (make-string-output-stream)))
                 (flush)
                 (take-char reader)
                 (read-json-escape reader stream)
                 (setf start (reader-position reader)))
                (t
                 (fail-text reader "A string can't hold ~A: write it as an escape sequence"
                            (char-text char)))))))))

;;; Numbers

(defun digits-end (text start end)
  "Where the ASCII digits that START is at end in TEXT."
  (or (position-if-not #'ascii-digit-p text :start start :end end) end))

(defun parse-json-number (text start end)
  "The number that starts at START in TEXT, by JSON's grammar.  Returns its value, a
rational, :-ZERO, or :INFINITY for one far too large, and where it ends.  Returns NIL
if there is none, or :TOO-LONG if it has more digits than any number needs."
  (flet ((char-at-p (position chars)
           (and (< position end) (find (char text position) chars))))
    (let* ((negative-p (char-at-p start "-"))
           (whole (if negative-p (1+ start) start))
           (whole-end (digits-end text whole end))
           (fraction (if (char-at-p whole-end ".") (1+ whole-end) whole-end))
           (fraction-end (if (= fraction whole-end) whole-end (digits-end text fraction end)))
           (exponent (and (char-at-p fraction-end "eE") (1+ fraction-end)))
           (exponent-digits (and exponent
                                 (if (char-at-p exponent "+-") (1+ exponent) exponent)))
           (exponent-end (and exponent (digits-end text exponent-digits end))))
      (cond ((or (= whole whole-end)
                 (and (char= (char text whole) #\0) (> whole-end (1+ whole)))
                 (and (/= fraction whole-end) (= fraction fraction-end))
                 (and exponent (= exponent-digits exponent-end)))
             nil)
            ((> (- (or exponent-end fraction-end) whole) +max-number-length+)
             :too-long)
            (t (let ((value (decimal-rational
                             (+ (* (parse-integer text :start whole :end whole-end)
                                   (expt 10 (- fraction-end fraction)))
                                (if (= fraction fraction-end)
                                    0
                                    (parse-integer text :start fraction :end fraction-end)))
                             (- (if exponent
                                    ;; Nothing beyond a few thousand makes a difference.
                                    (max -1000000
                                         (min 1000000 (parse-integer text :start exponent :end exponent-end)))
                                    0)
                                (- fraction-end fraction)))))
                 (values (cond ((not negative-p) value)
                               ((eq value :infinity) :infinity)
                               ((zerop value) :-zero)
                               (t (- value)))
                         (or exponent-end fraction-end))))))))

(defun read-json-number (reader)
  "Step over a number, and return its value as PARSE-JSON-NUMBER does."
  (multiple-value-bind (value end)
      (parse-json-number (reader-text reader) (reader-position reader) (reader-end reader))
    (unless end
      (fail-text reader (if value "This number has too many digits" "This isn't a number")))
    (setf (reader-position reader) end)
    value))

(defun quoted-number (reader string)
  "The number that STRING, which READER has just read, holds from its start to its
end.  Signals INVALID-TEXT if it holds anything else."
  (multiple-value-bind (value end) (parse-json-number string 0 (length string))
    (unless (eql end (length string))
      (fail-text reader "This string doesn't hold a number"))
    value))

;;; Arrays and objects

(defun read-json-items (reader open close function)
  "Step over an array or an object, from the character OPEN to CLOSE, calling FUNCTION
where each item starts."
  (skip-blanks reader)
  (expect-char reader open)
  (descend reader)
  (skip-blanks reader)
  (unless (take-char-p reader close)
    (loop
      (funcall function)
      (skip-blanks reader)
      (when (take-char-p reader close)
        (return))
      (unless (take-char-p reader #\,)
        (fail-text reader "Expected \",\" or \"~A\" but found ~A" close
                   (char-text (next-char reader))))))
  (ascend reader))

(defun read-json-array (reader function)
  "Step over an array, calling FUNCTION where each element starts."
  (read-json-items reader #\[ #\] function))

(defun read-json-object (reader function)
  "Step over an object, calling FUNCTION with each name, where its value starts."
  (read-json-items reader #\{ #\}
                   (lambda ()
                     (let ((name (read-json-string reader)))
                       (skip-blanks reader)
                       (expect-char reader #\:)
                       (skip-blanks reader)
                       (funcall function name)))))

(defun skip-json-value (reader)
  "Step over a value of any kind."
  (case (skip-blanks reader)
    (#\" (read-json-string reader))
    (#\{ (read-json-object reader (lambda (name)
                                    (declare (ignore name))
                                    (skip-json-value reader))))
    (#\[ (read-json-array reader (lambda () (skip-json-value reader))))
    (#\t (expect-word reader "true"))
    (#\f (expect-word reader "false"))
    (#\n (expect-word reader "null"))
    (t (read-json-number reader)))
  nil)
