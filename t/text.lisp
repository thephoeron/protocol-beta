;;;; t/text.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.
(in-package #:protocol-beta-test)

;;; Strings are described by lists of code points, so that the tests say the
;;; same on a Lisp whose characters stop at 16 bits.

(defun code-points-string (codes)
  "The string this Lisp uses for the list of code points CODES."
  (with-output-to-string (out nil :element-type 'character)
    (dolist (code codes)
      (if (< code char-code-limit)
          (write-char (code-char code) out)
          (progn (write-char (code-char (+ #xD800 (ash (- code #x10000) -10))) out)
                 (write-char (code-char (+ #xDC00 (logand code #x3FF))) out))))))

(defun decode (octets &rest more)
  "OCTETS as a string, or NIL and the index where they go wrong."
  (apply #'protocol-beta::decode-utf-8 octets 0 (length octets) more))

(defparameter *known-text*
  '((() ())
    ((#x24) (#x24))
    ((#xA3) (#xC2 #xA3))
    ((#x20AC) (#xE2 #x82 #xAC))
    ((#x10348) (#xF0 #x90 #x8D #x88))
    ((#x0) (#x0))
    ((#x7F #x80 #x7FF #x800) (#x7F #xC2 #x80 #xDF #xBF #xE0 #xA0 #x80))
    ((#xD7FF #xE000 #xFFFF) (#xED #x9F #xBF #xEE #x80 #x80 #xEF #xBF #xBF))
    ((#x10000 #x10FFFF) (#xF0 #x90 #x80 #x80 #xF4 #x8F #xBF #xBF)))
  "Lists of code points and their UTF-8, the edges of each length among them.")

(deftest known-text
    (:suite text :claim "Known characters have their published UTF-8, both ways")
  (loop for (codes octets) in *known-text*
        for string = (code-points-string codes)
        do (expect-equal string (decode (apply #'octets octets)))
           (expect-equal octets (coerce (written #'protocol-beta::write-utf-8 string) 'list))))

(defun code-points (maximum-length)
  "A generator of lists of code points that UTF-8 can hold, all four sizes alike."
  (make-generator
   (lambda (prng)
     (loop repeat (prng-below prng (1+ maximum-length))
           collect (let ((code (prng-below prng (aref #(#x80 #x800 #x10000 #x110000)
                                                      (prng-below prng 4)))))
                     (if (<= #xD800 code #xDFFF) (- code #x800) code))))
   "lists of code points"))

(deftest text-round-trips
    (:suite text :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "Every string comes back from its UTF-8")
  (with-factors ((codes (code-points 40)))
    (let ((string (code-points-string codes)))
      (expect-equal string (decode (written #'protocol-beta::write-utf-8 string))))))

(defparameter *invalid-text*
  '((#x80) (#xBF) (#xC0 #x80) (#xC1 #xBF) (#xC2) (#xC2 #x41) (#xC2 #xC2)
    (#xE0 #x80 #x80) (#xE0 #x9F #xBF) (#xE2 #x82) (#xE2 #x28 #xA1) (#xE2 #x82 #x28)
    (#xED #xA0 #x80) (#xED #xBF #xBF)
    (#xF0 #x80 #x80 #x80) (#xF0 #x8F #xBF #xBF) (#xF0 #x90 #x8D) (#xF0 #x28 #x8C #xBC)
    (#xF0 #x90 #x28 #xBC) (#xF0 #x90 #x8D #x28)
    (#xF4 #x90 #x80 #x80) (#xF5 #x80 #x80 #x80) (#xFE) (#xFF))
  "Octets that aren't UTF-8: stray, overlong, cut short, surrogates, too large.")

(deftest invalid-text
    (:suite text :claim "Invalid UTF-8 is refused, at the first octet of the bad sequence")
  (dolist (octets *invalid-text*)
    (expect-values '(nil 0) (decode (apply #'octets octets)))
    (expect-values '(nil 2) (decode (apply #'octets #x41 #x42 octets)))
    (expect-equal nil (read-back #'protocol-beta::read-string (apply #'octets octets) (length octets)))))

(deftest text-inside-a-vector
    (:suite text :claim "A sequence that goes on after the end of the text is cut short, whatever follows")
  (loop for (nil octets) in *known-text*
        when octets
          do (let ((vector (apply #'octets octets)))
               (loop for end from 1 below (length octets)
                     do (multiple-value-bind (string wrong)
                            (protocol-beta::decode-utf-8 vector 0 end)
                          (expect (or string (< wrong end)))
                          (when string
                            (expect-equal (coerce (subseq vector 0 end) 'list)
                                          (coerce (written #'protocol-beta::write-utf-8 string)
                                                  'list))))))))

(deftest random-octets-as-text
    (:suite text :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "Octets that are accepted as text are exactly what the text is written as")
  (with-factors ((input (octet-vectors 4)))
    (let ((string (decode input)))
      (expect (or (null string)
                  (equalp input (written #'protocol-beta::write-utf-8 string)))))))

(deftest surrogate-pairs
    (:suite text :claim "Held as surrogate pairs, characters above U+FFFF read and write the same octets")
  (let ((octets (octets #x41 #xF0 #x9F #x98 #x81 #x42)))
    (if (code-char #xD83D)
        (let ((string (decode octets t)))
          (expect-equal '(#x41 #xD83D #xDE01 #x42) (map 'list #'char-code string))
          (expect (equalp octets (written #'protocol-beta::write-utf-8 string)))
          (dolist (half '((#xD83D) (#xDE01) (#x41 #xDE01) (#xD83D #x41) (#xDE01 #xD83D)))
            (expect-signals protocol-beta:encode-error
                (written #'protocol-beta::write-utf-8
                         (map 'string #'code-char half)))))
        ;; This Lisp has no characters for surrogates, so none can be written.
        (expect (> char-code-limit #x10000)))))
