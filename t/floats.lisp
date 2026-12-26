;;;; t/floats.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.
(in-package #:protocol-beta-test)

;;; Every float here is made and checked through its bits, never compared with
;;; =, so the tests mean the same on a Lisp without infinities, NaN, negative
;;; zero or subnormal numbers.

(defparameter *known-singles*
  '((#x00000000 0) (#x3F800000 1) (#xBF800000 -1) (#x40490FDB 13176795/4194304)
    (#x7F7FFFFF #.(* (1- (ash 1 24)) (ash 1 104)))       ; the largest
    (#x00800000 #.(/ (ash 1 126)))                       ; the smallest normal
    (#x007FFFFF #.(/ (1- (ash 1 23)) (ash 1 149)))       ; the largest subnormal
    (#x00000001 #.(/ (ash 1 149))))                      ; the smallest
  "Bits of single floats and the exact values they stand for.")

(defparameter *known-doubles*
  '((#x0000000000000000 0) (#x3FF0000000000000 1) (#xC000000000000000 -2)
    (#x3FB999999999999A #.(/ 3602879701896397 (ash 1 55)))   ; 0.1
    (#x7FEFFFFFFFFFFFFF #.(* (1- (ash 1 53)) (ash 1 971)))
    (#x0010000000000000 #.(/ (ash 1 1022)))
    (#x000FFFFFFFFFFFFF #.(/ (1- (ash 1 52)) (ash 1 1074)))
    (#x0000000000000001 #.(/ (ash 1 1074))))
  "Bits of double floats and the exact values they stand for.")

(deftest known-floats
    (:suite floats :claim "Known bits read as their exact values, and the values give the bits back")
  (loop for (bits value) in *known-singles*
        do (expect-equal value (rational (protocol-beta::bits-single bits)))
           (expect-equal bits (protocol-beta::single-bits (protocol-beta::bits-single bits)))
           (expect-equal bits (protocol-beta::single-bits value)))
  (loop for (bits value) in *known-doubles*
        do (expect-equal value (rational (protocol-beta::bits-double bits)))
           (expect-equal bits (protocol-beta::double-bits (protocol-beta::bits-double bits)))
           (expect-equal bits (protocol-beta::double-bits value))))

(defun nan-bits-p (bits fraction-size)
  "True if BITS, with a fraction of FRACTION-SIZE bits, are a NaN's."
  (let ((exponent-size (if (= fraction-size 23) 8 11)))
    (and (= (ldb (byte exponent-size fraction-size) bits) (1- (ash 1 exponent-size)))
         (plusp (ldb (byte fraction-size 0) bits)))))

(defun same-float-bits-p (before after fraction-size)
  "True if BEFORE and AFTER are the same bits, or both a NaN's."
  (or (= before after)
      (and (nan-bits-p before fraction-size) (nan-bits-p after fraction-size))))

(defun call-both-ways (function)
  "Call FUNCTION with this Lisp's own access to float bits, and without it."
  (funcall function)
  (when protocol-beta::*native-float-bits-p*
    (let ((protocol-beta::*native-float-bits-p* nil))
      (funcall function))))

(deftest floats-round-trip
    (:suite floats :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "Any 32 or 64 bits come back from the float they are read as, by arithmetic too")
  (with-factors ((single (integers 0 (1- (ash 1 32)))) (double (integers 0 (1- (ash 1 64)))))
    (expect (same-float-bits-p single (protocol-beta::single-bits (protocol-beta::bits-single single)) 23))
    (expect (same-float-bits-p double (protocol-beta::double-bits (protocol-beta::bits-double double)) 52))
    (unless (or (nan-bits-p single 23) (nan-bits-p double 52))
      (let* ((protocol-beta::*native-float-bits-p* nil)
             (value (protocol-beta::bits-single single))
             (wide (protocol-beta::bits-double double)))
        (expect-equal single (protocol-beta::single-bits value))
        (expect-equal double (protocol-beta::double-bits wide))))))

(deftest subnormals-round-trip
    (:suite floats :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "Subnormal numbers, which few random bits are, come back too, with their exact values")
  (with-factors ((single (unsigned 23)) (double (unsigned 52)) (sign (integers 0 1)))
    (call-both-ways
     (lambda ()
       (let ((single (logior (ash sign 31) (max single 1)))
             (double (logior (ash sign 63) (max double 1))))
         (expect-equal single (protocol-beta::single-bits (protocol-beta::bits-single single)))
         (expect-equal (* (if (zerop sign) 1 -1) (/ (ldb (byte 31 0) single) (ash 1 149)))
                       (rational (protocol-beta::bits-single single)))
         (expect-equal double (protocol-beta::double-bits (protocol-beta::bits-double double))))))))

(deftest special-floats
    (:suite floats :claim "Infinities, NaN and negative zero are told apart and written back, as floats or as keywords")
  (loop for (kind single double) in '((:infinity #x7F800000 #x7FF0000000000000)
                                      (:-infinity #xFF800000 #xFFF0000000000000)
                                      (:nan #x7FC00000 #x7FF8000000000000)
                                      (:finite #x80000000 #x8000000000000000))
        do (let ((value (protocol-beta::bits-single single))
                 (wide (protocol-beta::bits-double double)))
             (expect-equal kind (protocol-beta:classify-float value))
             (expect-equal kind (protocol-beta:classify-float wide))
             (expect (same-float-bits-p single (protocol-beta::single-bits value) 23))
             (expect (same-float-bits-p double (protocol-beta::double-bits wide) 52))
             ;; From one width to the other
             (expect (same-float-bits-p single (protocol-beta::single-bits wide) 23))
             (expect (same-float-bits-p double (protocol-beta::double-bits value) 52)))
           (let ((keyword (if (eq kind :finite) :-zero kind)))
             (expect-equal kind (protocol-beta:classify-float keyword))
             (expect-equal single (protocol-beta::single-bits keyword))
             (expect-equal double (protocol-beta::double-bits keyword))))
  (let ((protocol-beta::*native-float-bits-p* nil))
    (dolist (bits '(#x7F800000 #xFF800000 #x7FC00000))
      (let ((value (protocol-beta::bits-single bits)))
        (expect (or (floatp value) (typep value 'protocol-beta::float-sentinel)))))
    (expect-equal :finite (protocol-beta:classify-float 1.0))
    (expect-equal #x80000000 (protocol-beta::single-bits (protocol-beta::bits-single #x80000000)))))

(deftest finite-numbers-classify
    (:suite floats :claim "Every real number is :FINITE, and anything else is a type error")
  (dolist (value '(0 -7 1/3 1.0 1d300))
    (expect-equal :finite (protocol-beta:classify-float value)))
  (expect-signals type-error (protocol-beta:classify-float :zero))
  (expect-signals type-error (protocol-beta:classify-float "1")))

(deftest rounding
    (:suite floats :claim "A number between two floats is written as the nearer one, ties to even")
  (let ((one #x3F800000) (step (/ (ash 1 23))))
    (expect-equal one (protocol-beta::single-bits (+ 1 (* 1/2 step))))
    (expect-equal (+ one 2) (protocol-beta::single-bits (+ 1 (* 3/2 step))))
    (expect-equal (+ one 1) (protocol-beta::single-bits (+ 1 (* 51/100 step))))
    ;; Carrying into the next power of two
    (expect-equal #x40000000 (protocol-beta::single-bits (- 2 (* 1/8 step))))
    (expect-equal #x3DCCCCCD (protocol-beta::single-bits 1/10))
    (expect-equal #x3DCCCCCD (protocol-beta::single-bits 0.1d0))
    (expect-equal #x3FB999999999999A (protocol-beta::double-bits 1/10))
    ;; Half of the smallest subnormal rounds to zero, and more than half up
    (expect-equal 0 (protocol-beta::single-bits (/ (ash 1 150))))
    (expect-equal 1 (protocol-beta::single-bits (* 3/2 (/ (ash 1 150)))))))

(deftest rounding-is-to-the-nearest
    (:suite floats :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "No neighbouring float is nearer to a rational number than the one it is written as")
  ;; Not compared with COERCE, which on Clozure CL 1.14 is one place off for
  ;; some ratios, such as 21988432835014269128/322029.
  (with-factors ((numerator (unsigned 80)) (denominator (integers 1 1000000)))
    (let ((value (/ (1+ numerator) denominator)))
      (flet ((distance (bits)
               (abs (- value (protocol-beta::finite-bits-rational
                              protocol-beta::*double-format* bits)))))
        (let ((bits (protocol-beta::double-bits value)))
          (expect (<= (distance bits) (distance (1- bits))))
          (expect (<= (distance bits) (distance (1+ bits)))))))))

(deftest numbers-without-a-float
    (:suite floats :claim "By arithmetic, zero reads as zero, and a number this Lisp has no float for as itself")
  (let ((protocol-beta::*native-float-bits-p* nil))
    (expect-equal 0 (rational (protocol-beta::bits-double 0)))
    (expect-equal 0 (rational (protocol-beta::bits-single 0))))
  (dolist (number (list 1/3 (ash 1 2000) (/ (ash 1 2000))))
    (expect-equal number (protocol-beta::float-exactly protocol-beta::*double-format* number)))
  ;; LispWorks gives an infinity for a number out of range; no Lisp may stumble
  ;; over one.
  (loop for bits in '(#x7FF0000000000000 #xFFF0000000000000 #x7FF8000000000000)
        for value = (protocol-beta::bits-double bits)
        when (floatp value)
          do (expect-equal nil (protocol-beta::float-equals-p value (ash 1 2000))))
  (expect-equal 1/4 (rational (protocol-beta::float-exactly protocol-beta::*double-format* 1/4))))

(deftest too-large-for-the-format
    (:suite floats :claim "A finite number beyond the largest float has no bits")
  (expect-equal nil (protocol-beta::single-bits (ash 1 128)))
  (expect-equal nil (protocol-beta::single-bits (- (ash 1 128) (ash 1 103))))
  (expect-equal #x7F7FFFFF (protocol-beta::single-bits (- (ash 1 128) (ash 1 103) 1)))
  (expect-equal nil (protocol-beta::single-bits 1d300))
  (expect-equal nil (protocol-beta::double-bits (- (ash 1 1024)))))
