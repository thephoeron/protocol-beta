;;;; src/text.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.
(in-package #:protocol-beta)

;;; UTF-8, by way of babel.  It refuses overlong forms, encoded surrogates and
;;; anything above U+10FFFF when it decodes.  Two things it lets through are
;;; checked here: a surrogate in a string to be encoded, and a character that
;;; this Lisp doesn't have in octets to be decoded.

(deftype octets ()
  "The vectors of octets the library reads from and returns."
  '(simple-array (unsigned-byte 8) (*)))

(deftype octets-variable ()
  "OCTETS, as the type of a variable that holds them.  It is wider in ECL, which checks such
a declaration each time and takes long to."
  #+ecl 'vector
  #-ecl 'octets)

(deftype index ()
  "An index into a vector, or its length."
  '(integer 0 #.array-dimension-limit))

(defconstant +narrow-characters-p+ (<= char-code-limit #x10000)
  "True if this Lisp has no characters above U+FFFF, as ABCL and CMUCL don't.")

(defun surrogate-p (char)
  "True if CHAR is half of a surrogate pair, which UTF-8 has no form for."
  (<= #xD800 (char-code char) #xDFFF))

(defun wide-character-position (octets start end)
  "Where valid UTF-8 in OCTETS from START to END has its first character above U+FFFF, or
NIL."
  (declare (type octets octets) (type index start end))
  (loop for index of-type index from start below end
        when (>= (aref octets index) #xF0)
          return index))

(defun decode-utf-8 (octets start end &optional (narrow +narrow-characters-p+))
  "The string that OCTETS from START to END hold as UTF-8.  If there is none, returns NIL,
the name of the DECODE-ERROR that says why, and where babel or this function found that
out.  With NARROW, a character above U+FFFF is an UNSUPPORTED-CHARACTER."
  (declare (type octets octets) (type index start end))
  (handler-case (let ((string (babel:octets-to-string octets :start start :end end
                                                             :encoding :utf-8 :errorp t))
                      (wide (and narrow (wide-character-position octets start end))))
                  (if wide
                      (values nil 'unsupported-character wide)
                      string))
    (babel-encodings:character-decoding-error (condition)
      (values nil 'invalid-utf-8 (babel-encodings:character-coding-error-position condition)))))

(defun encode-utf-8 (string)
  "STRING, which has no surrogates, as octets of UTF-8."
  (babel:string-to-octets string :encoding :utf-8 :errorp t :use-bom nil))
