;;;; src/text.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.
(in-package #:protocol-beta)

;;; UTF-8, strictly: no overlong forms, no encoded surrogates, nothing above
;;; U+10FFFF.  On a Lisp whose characters stop at 16 bits, a character above
;;; U+FFFF is held as a surrogate pair, as Java and CMUCL do.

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
  "True if characters above U+FFFF have to be held as surrogate pairs.")

(defun sequence-length (octets position end)
  "The length of the UTF-8 sequence of OCTETS at POSITION, before END.
Returns NIL if there is no valid one."
  (declare (type octets octets) (type index position end))
  (let ((lead (aref octets position)))
    (flet ((continuation-p (offset low high)
             (let ((index (+ position offset)))
               (and (< index end) (<= low (aref octets index) high)))))
      (cond ((< lead #x80) 1)
            ((< lead #xC2) nil)
            ((< lead #xE0) (and (continuation-p 1 #x80 #xBF) 2))
            ((< lead #xF0)
             (and (continuation-p 1
                                  (if (= lead #xE0) #xA0 #x80)
                                  (if (= lead #xED) #x9F #xBF))
                  (continuation-p 2 #x80 #xBF)
                  3))
            ((< lead #xF5)
             (and (continuation-p 1
                                  (if (= lead #xF0) #x90 #x80)
                                  (if (= lead #xF4) #x8F #xBF))
                  (continuation-p 2 #x80 #xBF)
                  (continuation-p 3 #x80 #xBF)
                  4))
            (t nil)))))

(defun measure-utf-8 (octets start end &optional (narrow +narrow-characters-p+))
  "The number of characters that OCTETS from START to END hold as UTF-8.
If they aren't valid UTF-8, returns NIL and the index of the first octet of the
first invalid sequence.  With NARROW, a character above U+FFFF counts as two."
  (declare (type octets octets) (type index start end))
  (let ((count 0)
        (position start))
    (declare (type index count position))
    (loop while (< position end)
          do (let ((length (sequence-length octets position end)))
               (unless length
                 (return-from measure-utf-8 (values nil position)))
               (incf position (the (integer 1 4) length))
               (incf count (if (and narrow (= length 4)) 2 1))))
    count))

(defun decode-character (octets position length)
  "The code point of the valid UTF-8 sequence of LENGTH octets at POSITION."
  (declare (type octets octets) (type index position) (type (integer 1 4) length))
  (flet ((bits (offset shift)
           (ash (logand (aref octets (+ position offset)) #x3F) shift)))
    (ecase length
      (1 (aref octets position))
      (2 (logior (ash (logand (aref octets position) #x1F) 6) (bits 1 0)))
      (3 (logior (ash (logand (aref octets position) #x0F) 12) (bits 1 6) (bits 2 0)))
      (4 (logior (ash (logand (aref octets position) #x07) 18)
                 (bits 1 12) (bits 2 6) (bits 3 0))))))

(defun decode-utf-8 (octets start end &optional (narrow +narrow-characters-p+))
  "The string that OCTETS from START to END hold as UTF-8.
If they aren't valid UTF-8, returns NIL and the index where they go wrong."
  (declare (type octets octets) (type index start end))
  (multiple-value-bind (count wrong) (measure-utf-8 octets start end narrow)
    (if (null count)
        (values nil wrong)
        (let ((string (make-string count :element-type 'character))
              (position start)
              (index 0))
          (declare (type index position index))
          (flet ((store (code)
                   (setf (char string index) (code-char code))
                   (incf index)))
            (loop while (< position end)
                  do (let* ((length (sequence-length octets position end))
                            (code (decode-character octets position length)))
                       (cond ((and narrow (> code #xFFFF))
                              (store (+ #xD800 (ash (- code #x10000) -10)))
                              (store (+ #xDC00 (logand code #x3FF))))
                             (t (store code)))
                       (incf position (the (integer 1 4) length)))))
          string))))

(defun code-point-before (string end)
  "The code point that ends just before END in STRING, and where it starts.
Joins a surrogate pair.  Returns NIL for a surrogate without its partner."
  (declare (type string string) (type index end))
  (let* ((position (1- end))
         (code (char-code (char string position))))
    (cond ((not (<= #xD800 code #xDFFF)) (values code position))
          ((or (< code #xDC00) (zerop position)) nil)
          (t (let ((high (char-code (char string (1- position)))))
               (if (<= #xD800 high #xDBFF)
                   (values (+ #x10000 (ash (- high #xD800) 10) (- code #xDC00))
                           (1- position))
                   nil))))))
