;;;; src/tokenizer.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; The tokens of the .proto language.  The tokenizer works on octets, not
;;; characters, as protoc does: only strings and comments may hold anything but
;;; ASCII, and no Lisp's external formats or line endings come into it.  It
;;; never uses the Lisp reader and never interns a symbol.

(defconstant +default-max-schema-size+ (* 16 1024 1024)
  "The largest .proto file read unless the caller says otherwise: 16 MiB.")

(define-condition schema-error (protocol-beta-error)
  ((file :initarg :file :initform nil :reader schema-error-file
         :documentation "The name of the .proto file, or NIL.")
   (line :initarg :line :initform nil :reader schema-error-line
         :documentation "The line where the trouble was found, from 1, or NIL.")
   (column :initarg :column :initform nil :reader schema-error-column
           :documentation "The column where the trouble was found, from 1, or NIL.")
   (reason :initarg :reason :reader schema-error-reason
           :documentation "What is wrong, as a sentence."))
  (:documentation "A .proto file that can't be read or isn't valid.")
  (:report (lambda (condition stream)
             (format stream "~@[~A:~]~@[~D:~]~@[~D: ~]~A"
                     (schema-error-file condition) (schema-error-line condition)
                     (schema-error-column condition) (schema-error-reason condition)))))

(defstruct (token (:copier nil) (:predicate nil))
  "A token of a .proto file.  The type says what the value is:
:IDENTIFIER, a string; :SYMBOL, a character; :STRING, the octets it stands for;
:INTEGER, an integer; :FLOAT, a real number or a FLOAT-SENTINEL; :END, NIL."
  (type :end :type symbol :read-only t)
  (value nil :read-only t)
  (line 1 :type index :read-only t)
  (column 1 :type index :read-only t)
  (comment nil :type (or null string))
  (trailing-comment nil :type (or null string)))

(defstruct (scanner (:copier nil) (:predicate nil)
                    (:constructor make-scanner (file octets)))
  "Where the tokenizer is in the octets of a file."
  (file nil :read-only t)
  (octets nil :type octets :read-only t)
  (position 0 :type index)
  (line 1 :type index)
  (line-start 0 :type index))

(defun scanner-column (scanner)
  "The column SCANNER is at, from 1."
  (1+ (- (scanner-position scanner) (scanner-line-start scanner))))

(defun fail-scanning (scanner control &rest arguments)
  "Signal a SCHEMA-ERROR where SCANNER is, with a reason made as FORMAT does."
  (error 'schema-error :file (scanner-file scanner) :line (scanner-line scanner)
                       :column (scanner-column scanner)
                       :reason (apply #'format nil control arguments)))

(defun look (scanner &optional (offset 0))
  "The character OFFSET octets ahead of SCANNER, or NIL at the end.
An octet beyond ASCII comes as the character with that code."
  (let ((position (+ (scanner-position scanner) offset)))
    (when (< position (length (scanner-octets scanner)))
      (code-char (aref (scanner-octets scanner) position)))))

(defun advance (scanner)
  "Step over the character SCANNER is at, and return it."
  (let ((char (look scanner)))
    (incf (scanner-position scanner))
    (when (eql char #\Newline)
      (incf (scanner-line scanner))
      (setf (scanner-line-start scanner) (scanner-position scanner)))
    char))

;;; Characters

(defun ascii-letter-p (char)
  "True if CHAR may start an identifier."
  (or (char<= #\a char #\z) (char<= #\A char #\Z) (char= char #\_)))

(defun ascii-digit-p (char)
  "True if CHAR is a decimal digit."
  (char<= #\0 char #\9))

(defun identifier-character-p (char)
  "True if CHAR may be part of an identifier."
  (or (ascii-letter-p char) (ascii-digit-p char)))

(defun identifier-string-p (string)
  "True if STRING is an identifier."
  (and (plusp (length string)) (ascii-letter-p (char string 0))
       (every #'identifier-character-p string)))

(defun blank-p (char)
  "True if CHAR is white space."
  (member (char-code char) '(9 10 11 12 13 32)))

(defun scan-while (scanner predicate)
  "Step over the characters that satisfy PREDICATE, and return them as a string."
  (let ((start (scanner-position scanner)))
    (loop for char = (look scanner)
          while (and char (funcall predicate char))
          do (advance scanner))
    (map 'string #'code-char
         (subseq (scanner-octets scanner) start (scanner-position scanner)))))

;;; Comments, given out as descriptor.proto's SourceCodeInfo says.  The comment
;;; just above a token, with no empty line between them, belongs to it.  One
;;; that starts on the line where a token ends, or on the next line if an empty
;;; line follows it, is that token's trailing comment.

(defun comment-text (scanner start end)
  "The text of the comment between START and END, UTF-8 if it is valid."
  (let ((octets (remove 13 (subseq (scanner-octets scanner) start end))))
    (or (decode-utf-8 octets 0 (length octets))
        (map 'string #'code-char octets))))

(defun scan-line-comments (scanner single-p)
  "Step over a // comment and, unless SINGLE-P, those on the lines right below
it.  Returns their text."
  (with-output-to-string (text)
    (loop
      (advance scanner)
      (advance scanner)
      (let ((start (scanner-position scanner)))
        (loop until (member (look scanner) '(nil #\Newline))
              do (advance scanner))
        (write-line (comment-text scanner start (scanner-position scanner)) text))
      (let ((offset (loop for offset from (if (look scanner) 1 0)
                          while (member (look scanner offset) '(#\Space #\Tab))
                          finally (return offset))))
        (unless (and (not single-p)
                     (eql (look scanner offset) #\/) (eql (look scanner (1+ offset)) #\/))
          (return))
        (loop repeat offset do (advance scanner))))))

(defun scan-block-comment (scanner)
  "Step over a /* */ comment, and return its text without the leading asterisks."
  (let ((line (scanner-line scanner)) (column (scanner-column scanner)))
    (advance scanner)
    (advance scanner)
    (let ((start (scanner-position scanner)))
      (loop until (and (eql (look scanner) #\*) (eql (look scanner 1) #\/))
            do (unless (look scanner)
                 (error 'schema-error :file (scanner-file scanner) :line line :column column
                                      :reason "The comment that starts here has no end."))
               (advance scanner))
      (let ((text (comment-text scanner start (scanner-position scanner))))
        (advance scanner)
        (advance scanner)
        (with-output-to-string (out)
          (loop for line in (split-lines text)
                for rest = (string-left-trim '(#\Space #\Tab) line)
                for first-p = t then nil
                do (unless first-p
                     (terpri out))
                   (write-string (cond (first-p line)
                                       ((and (plusp (length rest)) (char= (char rest 0) #\*))
                                        (subseq rest 1))
                                       (t rest))
                                 out)))))))

(defun split-lines (text)
  "The lines of TEXT, a list of strings."
  (loop with start = 0
        for end = (position #\Newline text :start start)
        collect (subseq text start end)
        while end
        do (setf start (1+ end))))

(defun scan-blanks (scanner token)
  "Step over white space and comments after TOKEN, the last token or NIL.
Gives TOKEN its trailing comment, and returns the comment that belongs to
whatever comes next, or NIL."
  (let ((last-line (and token (scanner-line scanner)))
        (comment nil)
        (next-line-p nil))
    (flet ((trail (text)
             (setf (token-trailing-comment token) text)))
      (loop
        (loop with newlines = 0
              for char = (look scanner)
              while (and char (blank-p char))
              do (when (char= char #\Newline)
                   (incf newlines)
                   (when (and (> newlines 1) comment)
                     (when (and next-line-p (null (token-trailing-comment token)))
                       (trail comment))
                     (setf comment nil)))
                 (advance scanner))
        (let ((line (scanner-line scanner)))
          (unless (and (eql (look scanner) #\/) (member (look scanner 1) '(#\/ #\*)))
            (return comment))
          (let ((text (if (eql (look scanner 1) #\/)
                          (scan-line-comments scanner (eql line last-line))
                          (scan-block-comment scanner))))
            (cond ((eql line last-line) (trail text))
                  (t (setf comment text
                           next-line-p (and token (= line (1+ last-line))))))))))))

;;; Numbers

(defconstant +max-number-length+ 1000
  "The longest number read, in characters.  No number in range needs so many.")

(defun decimal-rational (digits exponent)
  "DIGITS, an integer, times ten to the EXPONENT, or :INFINITY if that is far
beyond the largest double.  Never builds a number much larger than that."
  (let ((size (+ exponent (* 0.302 (integer-length digits)))))
    (cond ((zerop digits) 0)
          ((> size 400) :infinity)
          ((< size -400) 0)
          (t (* digits (expt 10 exponent))))))

(defun scan-exponent (scanner)
  "Step over an exponent such as e-10, and return it as an integer."
  (advance scanner)
  (let* ((sign (if (member (look scanner) '(#\+ #\-)) (advance scanner) #\+))
         (digits (scan-while scanner #'ascii-digit-p)))
    (when (string= digits "")
      (fail-scanning scanner "\"e\" must be followed by an exponent."))
    ;; Nothing beyond a few thousand makes a difference.
    (let ((value (if (> (length (string-left-trim "0" digits)) 6)
                     1000000
                     (parse-integer digits))))
      (if (char= sign #\-) (- value) value))))

(defun scan-decimal (scanner)
  "Step over a decimal number.  Returns its token's type and value."
  (let* ((whole (scan-while scanner #'ascii-digit-p))
         (point-p (and (eql (look scanner) #\.) (advance scanner)))
         (fraction (if point-p (scan-while scanner #'ascii-digit-p) ""))
         (exponent-p (member (look scanner) '(#\e #\E)))
         (exponent (if exponent-p (scan-exponent scanner) 0))
         (suffix-p (and (member (look scanner) '(#\f #\F)) (advance scanner))))
    (when (> (+ (length whole) (length fraction)) +max-number-length+)
      (fail-scanning scanner "This number has too many digits."))
    (if (or point-p exponent-p suffix-p)
        (values :float (decimal-rational (parse-integer (concatenate 'string whole fraction))
                                         (- exponent (length fraction))))
        (values :integer (parse-integer whole)))))

(defun scan-number (scanner)
  "Step over a number.  Returns its token's type and value."
  (multiple-value-bind (type value)
      (cond ((and (eql (look scanner) #\0) (member (look scanner 1) '(#\x #\X)))
             (advance scanner)
             (advance scanner)
             (let ((digits (scan-while scanner (lambda (char) (digit-char-p char 16)))))
               (unless (<= 1 (length digits) +max-number-length+)
                 (fail-scanning scanner "\"0x\" must be followed by a hexadecimal number."))
               (values :integer (parse-integer digits :radix 16))))
            ((and (eql (look scanner) #\0) (look scanner 1) (ascii-digit-p (look scanner 1)))
             (let ((digits (scan-while scanner #'ascii-digit-p)))
               (unless (and (every (lambda (char) (digit-char-p char 8)) digits)
                            (<= (length digits) +max-number-length+))
                 (fail-scanning scanner "A number that starts with 0 must be octal."))
               (values :integer (parse-integer digits :radix 8))))
            (t (scan-decimal scanner)))
    (let ((next (look scanner)))
      (when (and next (or (identifier-character-p next) (char= next #\.)))
        (fail-scanning scanner "A number must be followed by a space or a symbol.")))
    (values type value)))

;;; Strings

(defun scan-code (scanner radix minimum maximum)
  "Step over MINIMUM to MAXIMUM digits in RADIX, and return their value."
  (let ((value 0) (count 0))
    (loop while (and (< count maximum) (look scanner) (digit-char-p (look scanner) radix))
          do (setf value (+ (* value radix) (digit-char-p (advance scanner) radix)))
             (incf count))
    (when (< count minimum)
      (fail-scanning scanner "This escape sequence is too short."))
    value))

(defun scan-unicode-escape (scanner digits)
  "Step over the DIGITS of a \\u or \\U escape, joining a surrogate pair.
Returns the UTF-8 octets of the character."
  (let ((code (scan-code scanner 16 digits digits)))
    (when (and (<= #xD800 code #xDBFF) (eql (look scanner) #\\) (eql (look scanner 1) #\u))
      (advance scanner)
      (advance scanner)
      (let ((low (scan-code scanner 16 4 4)))
        (unless (<= #xDC00 low #xDFFF)
          (fail-scanning scanner "This escape sequence is half of a surrogate pair."))
        (setf code (+ #x10000 (ash (- code #xD800) 10) (- low #xDC00)))))
    (when (or (<= #xD800 code #xDFFF) (> code #x10FFFF))
      (fail-scanning scanner "This escape sequence is not a character."))
    (let ((writer (make-octet-writer)))
      (write-code-point writer code)
      (coerce (writer-result writer) 'list))))

(defun scan-escape (scanner)
  "Step over the rest of an escape sequence.  Returns the octets it stands for."
  (let ((char (look scanner)))
    (flet ((code (value) (advance scanner) (list value)))
      (case char
        (#\a (code 7)) (#\b (code 8)) (#\t (code 9)) (#\n (code 10))
        (#\v (code 11)) (#\f (code 12)) (#\r (code 13))
        ((#\\ #\' #\" #\?) (code (char-code char)))
        ((#\x #\X) (advance scanner) (list (scan-code scanner 16 1 2)))
        (#\u (advance scanner) (scan-unicode-escape scanner 4))
        (#\U (advance scanner) (scan-unicode-escape scanner 8))
        (t (if (and char (digit-char-p char 8))
               (list (logand (scan-code scanner 8 1 3) #xFF))
               (fail-scanning scanner "Invalid escape sequence in a string.")))))))

(defun scan-string (scanner)
  "Step over a string, and return the octets it stands for."
  (let ((quote (advance scanner))
        (octets (make-array 32 :element-type 'octet :adjustable t :fill-pointer 0)))
    (loop
      (let ((char (look scanner)))
        (cond ((or (member char '(nil #\Newline))
                   (and (char= char (code-char 13)) (eql (look scanner 1) #\Newline)))
               (fail-scanning scanner "The string has no end on this line."))
              ((char= char quote)
               (advance scanner)
               (return (coerce octets 'octets)))
              ((char= char #\\)
               (advance scanner)
               (dolist (octet (scan-escape scanner))
                 (vector-push-extend octet octets)))
              (t (vector-push-extend (char-code (advance scanner)) octets)))))))

;;; All the tokens of a file

(defun scan-token (scanner)
  "Step over one token.  Returns its type and value."
  (let ((char (look scanner)))
    (cond ((null char) (values :end nil))
          ((ascii-letter-p char)
           (values :identifier (scan-while scanner #'identifier-character-p)))
          ((or (ascii-digit-p char)
               (and (char= char #\.) (look scanner 1) (ascii-digit-p (look scanner 1))))
           (scan-number scanner))
          ((member char '(#\" #\'))
           (values :string (scan-string scanner)))
          ((< 32 (char-code char) 127)
           (values :symbol (advance scanner)))
          (t (fail-scanning scanner "Only strings and comments may hold this character.")))))

(defun tokenize (octets &optional file)
  "The tokens of the .proto file that holds OCTETS, a vector that ends with an
:END token.  FILE is the name to give in errors."
  (let ((scanner (make-scanner file octets))
        (tokens (make-array 256 :adjustable t :fill-pointer 0))
        (token nil))
    ;; A byte order mark says nothing in UTF-8.
    (when (and (>= (length octets) 3)
               (= (aref octets 0) #xEF) (= (aref octets 1) #xBB) (= (aref octets 2) #xBF))
      (setf (scanner-position scanner) 3))
    (loop
      (let* ((comment (scan-blanks scanner token))
             (line (scanner-line scanner))
             (column (scanner-column scanner)))
        (multiple-value-bind (type value) (scan-token scanner)
          (setf token (make-token :type type :value value :line line :column column
                                  :comment comment))
          (vector-push-extend token tokens)
          (when (eq type :end)
            (return (coerce tokens 'simple-vector))))))))
