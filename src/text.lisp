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

(deftype index ()
  "An index into a vector, or its length."
  '(integer 0 #.array-dimension-limit))

(defconstant +narrow-characters-p+ (<= char-code-limit #x10000)
  "True if this Lisp has no characters above U+FFFF, as ABCL and CMUCL don't.")

(defun surrogate-p (char)
  "True if CHAR is half of a surrogate pair, which UTF-8 has no form for."
  (<= #xD800 (char-code char) #xDFFF))

(defun wide-character-p (octets start end)
  "True if valid UTF-8 in OCTETS from START to END has a character above U+FFFF."
  (declare (type octets octets) (type index start end))
  (loop for index of-type index from start below end
          thereis (>= (aref octets index) #xF0)))

(defun decode-utf-8 (octets start end &optional (narrow +narrow-characters-p+))
  "The string that OCTETS from START to END hold as UTF-8.  If there is none, returns NIL
and the name of the DECODE-ERROR that says why: with NARROW, a character above U+FFFF is
an UNSUPPORTED-CHARACTER."
  (declare (type octets octets) (type index start end))
  (let ((string (handler-case (babel:octets-to-string octets :start start :end end
                                                             :encoding :utf-8 :errorp t)
                  (babel-encodings:character-decoding-error () nil))))
    (cond ((null string) (values nil 'invalid-utf-8))
          ((and narrow (wide-character-p octets start end)) (values nil 'unsupported-character))
          (t string))))

(defun encode-utf-8 (string)
  "STRING, which has no surrogates, as octets of UTF-8."
  (babel:string-to-octets string :encoding :utf-8 :errorp t :use-bom nil))
