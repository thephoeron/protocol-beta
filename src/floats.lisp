;;;; src/floats.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.
(in-package #:protocol-beta)

;;; Floating-point numbers and their IEEE 754 bits.
;;;
;;; Some Lisps give direct access to a float's bits; those functions are used
;;; where they exist.  Everywhere else the conversion is arithmetic.  A Lisp
;;; may also lack values that the format has:
;;;
;;; - Infinities, NaN and negative zero, if it can't represent them, are read
;;;   as the keywords :INFINITY, :-INFINITY, :NAN and :-ZERO.
;;; - A subnormal number that it can't represent is read as the rational it
;;;   stands for, so nothing is lost.
;;;
;;; On every Lisp, the keywords and any real number can be written.

(deftype octet ()
  "An 8-bit byte."
  '(unsigned-byte 8))

(deftype float-sentinel ()
  "The keywords that stand for values a Lisp may not have as floats."
  '(member :infinity :-infinity :nan :-zero))

;;; The two formats, as parameters of the arithmetic conversion.

(defstruct (float-format (:conc-name format-) (:copier nil) (:predicate nil))
  "An IEEE 754 binary interchange format."
  (type 'single-float :type symbol :read-only t)
  (fraction-bits 23 :type (integer 0 64) :read-only t)
  (exponent-bits 8 :type (integer 0 16) :read-only t))

(defun format-bias (format)
  "The exponent bias of FORMAT."
  (1- (ash 1 (1- (format-exponent-bits format)))))

(defun format-maximum-exponent (format)
  "The biased exponent that marks FORMAT's infinities and NaNs."
  (1- (ash 1 (format-exponent-bits format))))

(defvar *single-format* (make-float-format)
  "Protocol Buffers' float: IEEE 754 binary32.")

(defvar *double-format*
  (make-float-format :type 'double-float :fraction-bits 52 :exponent-bits 11)
  "Protocol Buffers' double: IEEE 754 binary64.")

;;; Arithmetic conversion, for every Lisp

(defun assemble-bits (format negative exponent fraction)
  "The bits of FORMAT with the sign NEGATIVE, biased EXPONENT and FRACTION."
  (logior (if negative
              (ash 1 (+ (format-exponent-bits format) (format-fraction-bits format)))
              0)
          (ash exponent (format-fraction-bits format))
          fraction))

(defun rational-bits (format number)
  "The bits of the value of FORMAT nearest to the rational NUMBER, ties to even.
Returns NIL for a NUMBER too large for the format."
  (if (zerop number)
      0
      (let* ((negative (minusp number))
             (magnitude (abs number))
             (precision (1+ (format-fraction-bits format)))
             (lowest (- 1 (format-bias format) (format-fraction-bits format)))
             ;; The power of two of the last place, first estimated from the
             ;; sizes of numerator and denominator.
             (place (max lowest
                         (- (integer-length (numerator magnitude))
                            (integer-length (denominator magnitude))
                            precision)))
             (digits (round (* magnitude (expt 2 (- place))))))
        ;; The estimate may be one too small, and rounding may carry.
        (loop while (> (integer-length digits) precision)
              do (incf place)
                 (setf digits (round (* magnitude (expt 2 (- place))))))
        (let ((exponent (if (< (integer-length digits) precision)
                            0
                            (+ (- place lowest) 1))))
          (if (>= exponent (format-maximum-exponent format))
              nil
              (assemble-bits format negative exponent
                             (ldb (byte (format-fraction-bits format) 0) digits)))))))

(defun sentinel-bits (format sentinel)
  "The bits of FORMAT for the FLOAT-SENTINEL SENTINEL; NaN is the quiet one."
  (let ((exponent (format-maximum-exponent format)))
    (ecase sentinel
      (:infinity (assemble-bits format nil exponent 0))
      (:-infinity (assemble-bits format t exponent 0))
      (:-zero (assemble-bits format t 0 0))
      (:nan (assemble-bits format nil exponent
                           (ash 1 (1- (format-fraction-bits format))))))))

(defun classify-bits (format bits)
  "Whether BITS are, in FORMAT, a finite number, an infinity or NaN.
Returns :FINITE, :INFINITY, :-INFINITY or :NAN."
  (let ((exponent (ldb (byte (format-exponent-bits format)
                             (format-fraction-bits format))
                       bits))
        (fraction (ldb (byte (format-fraction-bits format) 0) bits)))
    (cond ((< exponent (format-maximum-exponent format)) :finite)
          ((plusp fraction) :nan)
          ((logbitp (+ (format-exponent-bits format) (format-fraction-bits format))
                    bits)
           :-infinity)
          (t :infinity))))

(defun finite-bits-rational (format bits)
  "The exact value of the finite number whose BITS in FORMAT are given."
  (let* ((exponent (ldb (byte (format-exponent-bits format)
                              (format-fraction-bits format))
                        bits))
         (fraction (ldb (byte (format-fraction-bits format) 0) bits))
         (digits (if (zerop exponent)
                     fraction
                     (logior fraction (ash 1 (format-fraction-bits format)))))
         (place (- (max exponent 1) (format-bias format) (format-fraction-bits format)))
         (magnitude (* digits (expt 2 place))))
    (if (logbitp (+ (format-exponent-bits format) (format-fraction-bits format)) bits)
        (- magnitude)
        magnitude)))

(defun float-equals-p (float number)
  "True if FLOAT is exactly NUMBER, a rational.  An infinity or a NaN never is."
  ;; What RATIONAL does with those is up to the Lisp: most signal some error.
  (handler-case (= (rational float) number)
    (error () nil)))

(defun float-exactly (format number)
  "NUMBER, a rational that FORMAT can represent, as a float, or NUMBER itself
if this Lisp has no such float."
  ;; Out of range, most Lisps signal an ARITHMETIC-ERROR, ABCL signals a
  ;; TYPE-ERROR and LispWorks returns an infinity.
  (let ((result (handler-case (coerce number (format-type format))
                  ((or arithmetic-error type-error) () nil))))
    (if (and result (float-equals-p result number))
        result
        number)))

(defun negative-zero (type)
  "Negative zero as a float of TYPE, or :-ZERO if this Lisp has none."
  (let ((zero (- (coerce 0 type))))
    (if (minusp (float-sign zero))
        zero
        :-zero)))

(defun arithmetic-value (format bits)
  "The value of BITS in FORMAT by arithmetic: a float, or what stands for it."
  (let ((kind (classify-bits format bits)))
    (cond ((not (eq kind :finite)) kind)
          ((zerop bits) (coerce 0 (format-type format)))
          ((zerop (ldb (byte (+ (format-exponent-bits format)
                                (format-fraction-bits format))
                             0)
                       bits))
           (negative-zero (format-type format)))
          (t (float-exactly format (finite-bits-rational format bits))))))

(defun arithmetic-bits (format value)
  "The bits of VALUE, a finite float, in FORMAT by arithmetic."
  (if (zerop value)
      (assemble-bits format (minusp (float-sign value)) 0 0)
      (rational-bits format (rational value))))

;;; What each Lisp has of its own.  *NATIVE-FLOAT-BITS-P* says whether the
;;; next four functions reach the bits themselves, NaN payloads included.

(defparameter *native-float-bits-p*
  #+(or sbcl cmucl ccl abcl clasp lispworks) t
  #-(or sbcl cmucl ccl abcl clasp lispworks) nil
  "True if this Lisp gives access to the bits of its floats.")

(defun native-single-bits (value)
  "The 32 bits of the single float VALUE, where the Lisp can tell."
  #+sbcl (ldb (byte 32 0) (sb-kernel:single-float-bits value))
  #+cmucl (ldb (byte 32 0) (kernel:single-float-bits value))
  #+ccl (ldb (byte 32 0) (ccl::single-float-bits value))
  #+abcl (ldb (byte 32 0) (system:single-float-bits value))
  #+clasp (ldb (byte 32 0) (ext:single-float-to-bits value))
  #+lispworks (let ((vector (sys:make-typed-aref-vector 4)))
                (setf (sys:typed-aref 'single-float vector 0) value)
                (sys:typed-aref '(unsigned-byte 32) vector 0))
  #-(or sbcl cmucl ccl abcl clasp lispworks) (arithmetic-bits *single-format* value))

(defun native-double-bits (value)
  "The 64 bits of the double float VALUE, where the Lisp can tell."
  #+(or sbcl cmucl abcl)
  (logior (ash (ldb (byte 32 0) (#+sbcl sb-kernel:double-float-high-bits
                                 #+cmucl kernel:double-float-high-bits
                                 #+abcl system:double-float-high-bits
                                 value))
               32)
          (ldb (byte 32 0) (#+sbcl sb-kernel:double-float-low-bits
                            #+cmucl kernel:double-float-low-bits
                            #+abcl system:double-float-low-bits
                            value)))
  #+ccl (multiple-value-bind (high low) (ccl::double-float-bits value)
          (logior (ash (ldb (byte 32 0) high) 32) (ldb (byte 32 0) low)))
  #+clasp (ldb (byte 64 0) (ext:double-float-to-bits value))
  #+lispworks (let ((vector (sys:make-typed-aref-vector 8)))
                (setf (sys:typed-aref 'double-float vector 0) value)
                (logior (sys:typed-aref '(unsigned-byte 32) vector #-big-endian 0 #+big-endian 4)
                        (ash (sys:typed-aref '(unsigned-byte 32) vector #-big-endian 4 #+big-endian 0)
                             32)))
  #-(or sbcl cmucl ccl abcl clasp lispworks) (arithmetic-bits *double-format* value))

(defun signed-32 (bits)
  "The 32-bit two's complement integer whose bits are BITS."
  (if (logbitp 31 bits) (- bits #x100000000) bits))

(defun native-bits-single (bits)
  "The single float whose 32 bits are BITS, where the Lisp can make it."
  #+sbcl (sb-kernel:make-single-float (signed-32 bits))
  #+cmucl (kernel:make-single-float (signed-32 bits))
  #+ccl (ccl::host-single-float-from-unsigned-byte-32 bits)
  #+abcl (system:make-single-float (signed-32 bits))
  #+clasp (ext:bits-to-single-float bits)
  #+lispworks (let ((vector (sys:make-typed-aref-vector 4)))
                (setf (sys:typed-aref '(unsigned-byte 32) vector 0) bits)
                (sys:typed-aref 'single-float vector 0))
  #-(or sbcl cmucl ccl abcl clasp lispworks) (arithmetic-value *single-format* bits))

(defun native-bits-double (bits)
  "The double float whose 64 bits are BITS, where the Lisp can make it."
  #+sbcl (sb-kernel:make-double-float (signed-32 (ldb (byte 32 32) bits)) (ldb (byte 32 0) bits))
  #+cmucl (kernel:make-double-float (signed-32 (ldb (byte 32 32) bits)) (ldb (byte 32 0) bits))
  #+ccl (ccl::double-float-from-bits (ldb (byte 32 32) bits) (ldb (byte 32 0) bits))
  #+abcl (system:make-double-float (if (logbitp 63 bits) (- bits (ash 1 64)) bits))
  #+clasp (ext:bits-to-double-float bits)
  #+lispworks (let ((vector (sys:make-typed-aref-vector 8)))
                (setf (sys:typed-aref '(unsigned-byte 32) vector #-big-endian 0 #+big-endian 4)
                      (ldb (byte 32 0) bits)
                      (sys:typed-aref '(unsigned-byte 32) vector #-big-endian 4 #+big-endian 0)
                      (ldb (byte 32 32) bits))
                (sys:typed-aref 'double-float vector 0))
  #-(or sbcl cmucl ccl abcl clasp lispworks) (arithmetic-value *double-format* bits))

(defun special-float (kind type)
  "The float of TYPE that KIND, a FLOAT-SENTINEL, stands for, or KIND itself
where only the keyword will do.  Used where bits are out of reach."
  (declare (ignorable type))
  #+ecl (let ((single (eq type 'single-float)))
          (case kind
            (:infinity (if single ext:single-float-positive-infinity ext:double-float-positive-infinity))
            (:-infinity (if single ext:single-float-negative-infinity ext:double-float-negative-infinity))
            (:nan (coerce (ext:nan) type))
            (t kind)))
  #-ecl kind)

(defun float-kind (value)
  "What the float VALUE is: :FINITE, :INFINITY, :-INFINITY or :NAN.
Only for a Lisp that has no access to the bits of its floats."
  #+ecl (cond ((ext:float-nan-p value) :nan)
              ((ext:float-infinity-p value) (if (plusp value) :infinity :-infinity))
              (t :finite))
  #-ecl (progn value :finite))

;;; The conversions the rest of the library uses

(defun value-bits (format value)
  "The bits in FORMAT nearest to VALUE, a real number or FLOAT-SENTINEL.
Returns NIL for a finite VALUE too large for the format."
  (cond ((keywordp value) (sentinel-bits format value))
        ((not (floatp value)) (rational-bits format value))
        (*native-float-bits-p*
         (let* ((bits (if (typep value 'single-float)
                          (native-single-bits value)
                          (native-double-bits (coerce value 'double-float))))
                (from (if (typep value 'single-float) *single-format* *double-format*))
                (kind (classify-bits from bits)))
           (cond ((eq from format) bits)
                 ((not (eq kind :finite)) (sentinel-bits format kind))
                 (t (arithmetic-bits format value)))))
        ((eq (float-kind value) :finite) (arithmetic-bits format value))
        (t (sentinel-bits format (float-kind value)))))

(defun single-bits (value)
  "The 32 bits of VALUE as Protocol Buffers' float, or NIL if it is too large."
  (value-bits *single-format* value))

(defun double-bits (value)
  "The 64 bits of VALUE as Protocol Buffers' double, or NIL if it is too large."
  (value-bits *double-format* value))

(defun bits-value (format bits)
  "The value whose BITS in FORMAT are given, without native access."
  (let ((value (arithmetic-value format bits)))
    (if (keywordp value)
        (special-float value (format-type format))
        value)))

(defun bits-single (bits)
  "The value of the 32 BITS of a float: a single float, or what stands for it."
  (if *native-float-bits-p*
      (native-bits-single bits)
      (bits-value *single-format* bits)))

(defun bits-double (bits)
  "The value of the 64 BITS of a double: a double float, or what stands for it."
  (if *native-float-bits-p*
      (native-bits-double bits)
      (bits-value *double-format* bits)))

(defun classify-float (value)
  "Whether VALUE, as read from or written to a float or double field, is finite.
Returns :FINITE, :INFINITY, :-INFINITY or :NAN, whether VALUE is a float or one
of the keywords that stand for values this Lisp doesn't have."
  (check-type value (or real float-sentinel))
  (cond ((eq value :-zero) :finite)
        ((keywordp value) value)
        ((not (floatp value)) :finite)
        (*native-float-bits-p*
         (if (typep value 'single-float)
             (classify-bits *single-format* (native-single-bits value))
             (classify-bits *double-format* (native-double-bits (coerce value 'double-float)))))
        (t (float-kind value))))
