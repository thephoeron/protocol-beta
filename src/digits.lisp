;;;; src/digits.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; A float as decimal digits: the fewest that read back as the same bits, by the
;;; algorithm of Burger and Dybvig, "Printing floating-point numbers quickly and
;;; accurately" (PLDI 1996).  It works on integers alone, so every Lisp writes the
;;; same digits.

(defun digit-intervals (format bits)
  "Four integers for the positive finite number whose BITS in FORMAT are given: R and
S, whose ratio it is, and how far above and below R a number may be, over S, that
still reads as the same bits."
  (let* ((precision (1+ (format-fraction-bits format)))
         (fraction (ldb (byte (format-fraction-bits format) 0) bits))
         (exponent (ldb (byte (format-exponent-bits format) (format-fraction-bits format)) bits))
         (digits (if (zerop exponent) fraction (logior fraction (ash 1 (1- precision)))))
         (place (- (max exponent 1) (format-bias format) (format-fraction-bits format)))
         ;; Below a power of two the next number is only half as far away.
         (narrow-p (and (zerop fraction) (> exponent 1)))
         (scale (if narrow-p 4 2))
         (up (ash 1 (max place 0))))
    (values (* digits up scale)
            (* (ash 1 (max (- place) 0)) scale)
            (if narrow-p (* 2 up) up)
            up)))

(defun float-digits-in (format bits)
  "The digits of the positive finite number whose BITS in FORMAT are given, a string,
and the power of ten that a decimal point before the first of them is short by."
  (multiple-value-bind (r s above below) (digit-intervals format bits)
    ;; A number exactly between two reads as the even one.
    (let* ((even-p (evenp bits))
           (power (ceiling (* (- (integer-length r) (integer-length s) 1) 0.30103d0))))
      (flet ((past-top-p (r)
               (if even-p (>= (+ r above) s) (> (+ r above) s))))
        (if (minusp power)
            (let ((scale (expt 10 (- power))))
              (setf r (* r scale) above (* above scale) below (* below scale)))
            (setf s (* s (expt 10 power))))
        ;; The estimate is never too large, and at most a little too small.
        (loop while (past-top-p r)
              do (setf s (* s 10))
                 (incf power))
        (let ((digits (make-string-output-stream)))
          (loop
            (setf r (* r 10) above (* above 10) below (* below 10))
            (multiple-value-bind (digit rest) (floor r s)
              (let ((low-p (if even-p (<= rest below) (< rest below)))
                    (high-p (past-top-p rest)))
                (write-char (digit-char (if (or (not (or low-p high-p))
                                                (and low-p (or (not high-p) (< (* 2 rest) s))))
                                            digit
                                            (1+ digit)))
                            digits)
                (when (or low-p high-p)
                  (return (values (get-output-stream-string digits) power)))
                (setf r rest)))))))))

(defun write-decimal (digits power stream)
  "Write DIGITS with a decimal point POWER places after their start, or with an
exponent if that would take many zeros.  This is how JavaScript does it."
  (let ((count (length digits)))
    (cond ((<= count power 21)
           (write-string digits stream)
           (loop repeat (- power count) do (write-char #\0 stream)))
          ((< 0 power 22)
           (write-string digits stream :end power)
           (write-char #\. stream)
           (write-string digits stream :start power))
          ((< -6 power 1)
           (write-string "0." stream)
           (loop repeat (- power) do (write-char #\0 stream))
           (write-string digits stream))
          (t
           (write-char (char digits 0) stream)
           (when (> count 1)
             (write-char #\. stream)
             (write-string digits stream :start 1))
           (format stream "e~:[-~;+~]~D" (plusp power) (abs (1- power)))))))

(defun write-float-bits (format bits stream)
  "Write the finite number whose BITS in FORMAT are given with the fewest digits that
read back as the same bits."
  (let ((magnitude (ldb (byte (+ (format-exponent-bits format) (format-fraction-bits format)) 0) bits)))
    (when (/= bits magnitude)
      (write-char #\- stream))
    (if (zerop magnitude)
        (write-char #\0 stream)
        (multiple-value-call #'write-decimal (float-digits-in format magnitude) stream))))
