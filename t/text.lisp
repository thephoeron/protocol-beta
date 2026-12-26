;;;; t/text.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.
(in-package #:protocol-beta-test)

;;; Strings are described by lists of code points.  Some have characters that not
;;; every Lisp has: ABCL and CMUCL stop at U+FFFF.

(defun code-points-string (codes)
  "The string of the characters whose code points are CODES, or NIL if this Lisp doesn't
have them all."
  (when (every (lambda (code) (< code char-code-limit)) codes)
    (map 'string #'code-char codes)))

(defun decode (octets &rest more)
  "OCTETS as a string, or NIL, why they aren't one, and where that was found."
  (apply #'protocol-beta::decode-utf-8 octets 0 (length octets) more))

(defun refusal (octets &rest more)
  "NIL and why OCTETS aren't a string."
  (subseq (multiple-value-list (apply #'decode octets more)) 0 2))

(defparameter *known-text*
  '((() ())
    ((#x24) (#x24))
    ((#xA3) (#xC2 #xA3))
    ((#x20AC) (#xE2 #x82 #xAC))
    ((#x10348) (#xF0 #x90 #x8D #x88))
    ((#x0) (#x0))
    ((#x7F #x80 #x7FF #x800) (#x7F #xC2 #x80 #xDF #xBF #xE0 #xA0 #x80))
    ((#xD7FF #xE000 #xFFFF) (#xED #x9F #xBF #xEE #x80 #x80 #xEF #xBF #xBF))
    ((#x41 #x1F601 #x42) (#x41 #xF0 #x9F #x98 #x81 #x42))
    ((#x10000 #x10FFFF) (#xF0 #x90 #x80 #x80 #xF4 #x8F #xBF #xBF)))
  "Lists of code points and their UTF-8, the edges of each length among them.")

(deftest known-text
    (:suite text :claim "Known characters have their published UTF-8, both ways, or are refused where the Lisp doesn't have them")
  (loop for (codes octets) in *known-text*
        for string = (code-points-string codes)
        for vector = (apply #'octets octets)
        do (cond (string
                  (expect-equal string (decode vector))
                  (expect-equal octets (coerce (written #'protocol-beta::write-utf-8 string) 'list)))
                 (t
                  (expect-equal '(nil protocol-beta:unsupported-character) (refusal vector))))))

(defun code-points (maximum-length)
  "A generator of lists of code points that UTF-8 and this Lisp can hold, all sizes alike."
  (make-generator
   (lambda (prng)
     (loop repeat (prng-below prng (1+ maximum-length))
           collect (let ((code (prng-below prng (min char-code-limit
                                                     (aref #(#x80 #x800 #x10000 #x110000)
                                                           (prng-below prng 4))))))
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
    (:suite text :claim "Invalid UTF-8 is refused, whether it comes first or later")
  (dolist (octets *invalid-text*)
    (dolist (before '(() (#x41 #x42) (#xC3 #xA9)))
      (let ((vector (apply #'octets (append before octets))))
        (expect-equal '(nil protocol-beta:invalid-utf-8) (refusal vector))
        (expect-equal '(nil protocol-beta:invalid-utf-8) (refusal vector t))
        (expect (<= (length before) (nth-value 2 (decode vector)) (1- (length vector))))
        (expect-equal nil (read-back #'protocol-beta::read-string vector (length vector)))))))

(deftest text-inside-a-vector
    (:suite text :claim "A sequence that goes on after the end of the text is refused, whatever follows")
  (loop for (nil octets) in '((nil (#xC2 #xA3)) (nil (#xE2 #x82 #xAC)) (nil (#xF0 #x90 #x8D #x88)))
        for vector = (apply #'octets #x41 octets)
        do (loop for end from 2 to (length octets)
                 do (expect-values '(nil protocol-beta:invalid-utf-8 1)
                                   (protocol-beta::decode-utf-8 vector 0 end)))
           (expect-equal "A" (protocol-beta::decode-utf-8 vector 0 1))
           (expect-equal "" (protocol-beta::decode-utf-8 vector 1 1))))

(deftest characters-a-lisp-does-not-have
    (:suite text :claim "Where characters stop at U+FFFF, octets with one above that are refused, and all others are read")
  (loop for (codes octets) in *known-text*
        for vector = (apply #'octets octets)
        do (if (some (lambda (code) (> code #xFFFF)) codes)
               (expect-values (list nil 'protocol-beta:unsupported-character
                                    (position-if (lambda (octet) (>= octet #xF0)) vector))
                              (decode vector t))
               (expect-equal (code-points-string codes) (decode vector t))))
  (let ((octets (octets #xF0 #x90 #x80 #x80 #xEF #xBF #xBF)))
    (expect-equal (string (code-char #xFFFF)) (protocol-beta::decode-utf-8 octets 4 7 t)))
  (expect-equal (<= char-code-limit #x10000) protocol-beta::+narrow-characters-p+))

(deftest random-octets-as-text
    (:suite text :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "Octets that are accepted as text are exactly what the text is written as")
  (with-factors ((input (octet-vectors 4)))
    (let ((string (decode input)))
      (expect (or (null string)
                  (equalp input (written #'protocol-beta::write-utf-8 string)))))))

(deftest surrogates
    (:suite text :claim "A string that holds a surrogate can't be written, even one half beside the other")
  (dolist (codes '((#xD800) (#xDFFF) (#xD83D #xDE01) (#x41 #xDE01) (#xD83D #x41) (#xDE01 #xD83D)))
    ;; Some Lisps have no characters for surrogates.
    (when (every #'code-char codes)
      (let ((string (map 'string #'code-char codes)))
        (expect-signals protocol-beta:encode-error
            (written #'protocol-beta::write-utf-8 string))
        (expect-signals protocol-beta:encode-error (protocol-beta::string-octets string)))))
  (expect-equal '(#xED #x9F #xBF #xEE #x80 #x80)
                (coerce (written #'protocol-beta::write-utf-8
                                 (code-points-string '(#xD7FF #xE000)))
                        'list)))
