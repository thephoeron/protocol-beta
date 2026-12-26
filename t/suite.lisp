;;;; t/suite.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.
(in-package #:protocol-beta-test)

;;; The suites.  Run them with (asdf:test-system "protocol-beta") or
;;; (cl-falsify:run 'protocol-beta-test:all).
;;;
;;; Property tests run 300 trials and ask for a failure rate below 1/100:
;;; (trials-needed 1/100) is 299 failure-free trials at the default 95%
;;; confidence.  A pass corroborates a claim; it never proves it.

(defsuite all :documentation "Every test of PROTOCOL-BETA.")
(defsuite wire :parent all
  :documentation "Integers, tags, lengths, limits and skipping on the wire.")
(defsuite floats :parent all
  :documentation "Floating-point numbers and their bits.")
(defsuite text :parent all
  :documentation "UTF-8.")
(defsuite metaclass :parent all
  :documentation "What a message class needs from this Lisp's object system.")

;;; Helpers

(defun octets (&rest values)
  "A vector of octets holding VALUES."
  (coerce values '(simple-array (unsigned-byte 8) (*))))

(defun unsigned (bits)
  "A generator of unsigned integers of up to BITS bits, small ones as likely as
large ones."
  (make-generator (lambda (prng)
                    (let ((size (prng-below prng (1+ bits))))
                      (prng-below prng (ash 1 size))))
                  (format nil "integers of up to ~D bits" bits)))

(defun signed (bits)
  "A generator of BITS-bit two's complement integers of every magnitude."
  (make-generator (lambda (prng)
                    (let ((value (draw (unsigned (1- bits)) prng)))
                      (if (zerop (prng-below prng 2)) value (- -1 value))))
                  (format nil "signed ~D-bit integers" bits)))

(defun octet-vectors (maximum)
  "A generator of vectors of up to MAXIMUM random octets."
  (make-generator (lambda (prng)
                    (let ((vector (make-array (prng-below prng (1+ maximum))
                                              :element-type '(unsigned-byte 8))))
                      (map-into vector (lambda () (prng-below prng 256)))))
                  (format nil "up to ~D octets" maximum)))

(defun written (function &rest arguments)
  "What FUNCTION writes, called with a fresh writer and ARGUMENTS."
  (let ((writer (protocol-beta::make-octet-writer)))
    (apply function writer arguments)
    (protocol-beta::writer-result writer)))

(defun read-back (function octets &rest arguments)
  "What FUNCTION reads from OCTETS, called with a reader and ARGUMENTS."
  (apply function (protocol-beta::make-octet-reader octets) arguments))
