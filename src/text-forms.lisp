;;;; src/text-forms.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; The words, numbers and strings of Google's text format, and the names in brackets
;;; that stand for extensions and for the types of messages.

(defun skip-gaps (reader)
  "Step over white space and comments, and return the character after them, or NIL at the
end."
  (loop for char = (next-char reader)
        while char
        do (cond ((blank-p char) (incf (reader-position reader)))
                 ((char= char #\#)
                  (setf (reader-position reader)
                        (or (position #\Newline (reader-text reader)
                                      :start (reader-position reader) :end (reader-end reader))
                            (reader-end reader))))
                 (t (return))))
  (next-char reader))

(defun fail-text-at (reader position control &rest arguments)
  "Signal INVALID-TEXT at POSITION, where something that READER has read starts."
  (setf (reader-position reader) position)
  (apply #'fail-text reader control arguments))

(defun read-word (reader)
  "Step over a word: a letter or an underscore, and the letters, digits and underscores
after it.  Returns it, or NIL if READER isn't at one."
  (let ((start (reader-position reader)) (char (next-char reader)))
    (when (and char (ascii-letter-p char))
      (setf (reader-position reader)
            (or (position-if-not #'identifier-character-p (reader-text reader)
                                 :start start :end (reader-end reader))
                (reader-end reader)))
      (subseq (reader-text reader) start (reader-position reader)))))

;;; Numbers

(defun parse-text-integer (text start end radix)
  "The integer of the digits in RADIX that START is at in TEXT, and where they end.
Returns NIL if there are none."
  (let ((stop (or (position-if-not (lambda (char)
                                     (let ((weight (hexadecimal-weight char)))
                                       (and weight (< weight radix))))
                                   text :start start :end end)
                  end)))
    (cond ((= start stop) nil)
          ((> (- stop start) +max-number-length+) (values :infinity stop))
          (t (values (parse-integer text :start start :end stop :radix radix) stop)))))

(defun parse-text-decimal (text start end)
  "The decimal number that starts at START in TEXT, where it ends, and whether it is an
:INTEGER or a :FLOAT.  Returns NIL if there is none."
  (flet ((char-at-p (position chars)
           (and (< position end) (find (char text position) chars))))
    (let* ((whole-end (digits-end text start end))
           (fraction (if (char-at-p whole-end ".") (1+ whole-end) whole-end))
           (fraction-end (if (= fraction whole-end) whole-end (digits-end text fraction end)))
           (exponent (and (char-at-p fraction-end "eE") (1+ fraction-end)))
           (exponent-digits (and exponent
                                 (if (char-at-p exponent "+-") (1+ exponent) exponent)))
           (exponent-end (and exponent (digits-end text exponent-digits end)))
           (number-end (or exponent-end fraction-end))
           (suffix-p (char-at-p number-end "fF")))
      (cond ((or (and (= start whole-end) (= fraction fraction-end))
                 (and exponent (= exponent-digits exponent-end)))
             nil)
            (t (values (if (> (- number-end start) +max-number-length+)
                           :too-long
                           (decimal-value text start whole-end fraction fraction-end
                                          exponent exponent-end))
                       (if suffix-p (1+ number-end) number-end)
                       (if (or suffix-p exponent (/= fraction whole-end)) :float :integer)))))))

(defun parse-text-number (text start end)
  "The number without a sign that starts at START in TEXT: a rational, :INFINITY for one
far too large or :TOO-LONG.  Second, where it ends, and third, what it is: a :FLOAT, an
:INTEGER, or an integer in another :RADIX.  Returns NIL if there is none."
  (flet ((char-at (position)
           (and (< position end) (char text position))))
    (multiple-value-bind (radix digits)
        (cond ((not (eql (char-at start) #\0)) nil)
              ((member (char-at (1+ start)) '(#\x #\X)) (values 16 (+ start 2)))
              ((and (char-at (1+ start)) (ascii-digit-p (char-at (1+ start))))
               (values 8 (1+ start))))
      (multiple-value-bind (value number-end kind)
          (if radix
              (parse-text-integer text digits end radix)
              (parse-text-decimal text start end))
        (let ((next (and value (char-at number-end))))
          (if (or (null value)
                  (and next (or (identifier-character-p next) (char= next #\.))))
              nil
              (values value number-end (or kind :radix))))))))

(defun read-text-number (reader)
  "Step over a number without a sign.  Returns its value and kind, as PARSE-TEXT-NUMBER
does."
  (multiple-value-bind (value end kind)
      (parse-text-number (reader-text reader) (reader-position reader) (reader-end reader))
    (cond ((null value) (fail-text reader "This isn't a number"))
          ((eq value :too-long) (fail-text reader "This number has too many digits")))
    (setf (reader-position reader) end)
    (values value kind)))

(defun read-minus (reader)
  "Step over a minus sign and what follows it, up to a value, and return true, if READER is
at one."
  (when (take-char-p reader #\-)
    (skip-gaps reader)
    t))

(defun special-number (word)
  "The :INFINITY or :NAN that WORD stands for, in capitals or not, or NIL."
  (rest (assoc word '(("inf" . :infinity) ("infinity" . :infinity) ("nan" . :nan))
               :test #'string-equal)))

;;; Strings.  An escape sequence can stand for any octet, so what a string holds need not
;;; be characters.  Octets are gathered only once there is one that isn't ASCII.

(defstruct (string-parts (:copier nil) (:predicate nil))
  "What has been read of a string: OCTETS, a vector that grows, or NIL if there are none so
far, and after them CHARACTERS, a stream."
  (octets nil :type (or null vector))
  (characters (make-string-output-stream) :type stream :read-only t))

(defun finish-characters (reader parts)
  "The characters that PARTS has, which it has no more after that."
  (let ((string (get-output-stream-string (string-parts-characters parts))))
    (unless (whole-surrogates-p string)
      (fail-text reader "This string holds half of a surrogate pair"))
    string))

(defun flush-characters (reader parts)
  "Make octets of the characters that PARTS has."
  (let ((octets (or (string-parts-octets parts)
                    (setf (string-parts-octets parts)
                          (make-array 32 :element-type 'octet :adjustable t :fill-pointer 0)))))
    (loop for octet across (string-octets (finish-characters reader parts))
          do (vector-push-extend octet octets))))

(defun add-octet (reader parts octet)
  "Add OCTET, which an escape sequence stands for, to PARTS."
  (cond ((< octet 128) (write-char (code-char octet) (string-parts-characters parts)))
        (t (flush-characters reader parts)
           (vector-push-extend octet (string-parts-octets parts)))))

(defun read-digits (reader radix minimum maximum)
  "Step over MINIMUM to MAXIMUM digits in RADIX, and return their value."
  (let* ((start (reader-position reader))
         (end (min (reader-end reader) (+ start maximum))))
    (multiple-value-bind (value stop) (parse-text-integer (reader-text reader) start end radix)
      (unless (and value (>= (- stop start) minimum))
        (fail-text reader "This escape sequence needs ~:[~D~;at least ~D~] ~A digit~:P"
                   (/= minimum maximum) minimum
                   (if (= radix 8) "octal" "hexadecimal")))
      (setf (reader-position reader) stop)
      value)))

(defun read-text-escape (reader parts)
  "Step over what follows a backslash, and add what it stands for to PARTS."
  (let* ((char (next-char reader))
         (plain (assoc char '((#\a . 7) (#\b . 8) (#\t . 9) (#\n . 10) (#\v . 11) (#\f . 12)
                              (#\r . 13) (#\\ . 92) (#\' . 39) (#\" . 34) (#\? . 63)))))
    (cond (plain
           (take-char reader)
           (add-octet reader parts (rest plain)))
          ((member char '(#\x #\X))
           (take-char reader)
           (add-octet reader parts (read-digits reader 16 1 2)))
          ((member char '(#\u #\U))
           (take-char reader)
           (let* ((start (reader-position reader))
                  (digits (if (char= char #\u) 4 8))
                  (code (read-digits reader 16 digits digits)))
             (when (or (<= #xD800 code #xDFFF) (> code #x10FFFF))
               (fail-text-at reader start "U+~4,'0X isn't a character" code))
             (write-code code (string-parts-characters parts))))
          ((and char (digit-char-p char 8) (< (char-code char) 128))
           (add-octet reader parts (logand (read-digits reader 8 1 3) #xFF)))
          (t (fail-text reader "Expected an escape sequence but found ~A" (char-text char))))))

(defun read-text-literal (reader parts)
  "Step over one string in quotes, and add what it holds to PARTS."
  (let ((start (reader-position reader)) (quote (take-char reader)))
    (loop
      (let ((end (or (position-if (lambda (char)
                                    (or (char= char quote) (char= char #\\) (char= char #\Newline)
                                        (zerop (char-code char))))
                                  (reader-text reader)
                                  :start (reader-position reader) :end (reader-end reader))
                     (reader-end reader))))
        (write-string (reader-text reader) (string-parts-characters parts)
                      :start (reader-position reader) :end end)
        (setf (reader-position reader) end)
        (let ((char (take-char reader)))
          (cond ((eql char quote) (return))
                ((eql char #\\) (read-text-escape reader parts))
                ((and char (zerop (char-code char)))
                 (fail-text-at reader end "A string can't hold ~A: write it as an escape sequence"
                          (char-text char)))
                (t (fail-text-at reader start "This string has no end on its line"))))))))

(defun read-text-string (reader)
  "Step over a string, which can be in several parts, each in quotes.  Returns a string, or
octets if it has escape sequences for some that aren't ASCII."
  (let ((parts (make-string-parts)))
    (unless (member (next-char reader) '(#\" #\'))
      (fail-text reader "Expected a string but found ~A" (char-text (next-char reader))))
    (loop while (member (skip-gaps reader) '(#\" #\'))
          do (read-text-literal reader parts))
    (cond ((string-parts-octets parts)
           (flush-characters reader parts)
           (coerce (string-parts-octets parts) 'octets))
          (t (finish-characters reader parts)))))

;;; Names in brackets

(defun url-character-p (char)
  "True if CHAR may be in a type URL."
  (or (identifier-character-p char) (find char "-.~!$&()*+,;=%/")))

(defun bracketed-name-p (name)
  "True if NAME, which has only the characters of URLs, is the full name of an extension or
a type URL: a full name after something that ends in a slash."
  (let ((slash (position #\/ name :from-end t)))
    (and (every (lambda (part)
                  (and (plusp (length part))
                       (ascii-letter-p (char part 0))
                       (every #'identifier-character-p part)))
                (split-at #\. (subseq name (if slash (1+ slash) 0))))
         (or (null slash)
             (and (plusp slash)
                  (char/= (char name 0) #\/)
                  (loop for index = (position #\% name :end slash)
                          then (position #\% name :start (1+ index) :end slash)
                        while index
                        always (and (hexadecimal-weight (char name (+ index 1)))
                                    (hexadecimal-weight (char name (+ index 2))))))))))

(defun read-bracketed-name (reader)
  "Step over a name in brackets, and return it without the white space and comments that it
may have anywhere."
  (let* ((start (reader-position reader))
         (name (with-output-to-string (stream)
                 (expect-char reader #\[)
                 (loop for char = (skip-gaps reader)
                       while (and char (url-character-p char))
                       do (write-char (take-char reader) stream)))))
    (expect-char reader #\])
    (unless (bracketed-name-p name)
      (fail-text-at reader start "~S is neither the name of an extension nor a type URL" name))
    name))
