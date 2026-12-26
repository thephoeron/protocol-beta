;;;; src/json-forms.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; What ProtoJSON writes as a string of a certain form: octets in base 64, times,
;;; durations and field masks.  The functions that read one return NIL for a string
;;; that isn't of its form.

;;; Base 64

(defun base-64-text (octets)
  "OCTETS, a vector, in base 64 with padding."
  (cl-base64:usb8-array-to-base64-string (coerce-octets octets)))

(defun parse-base-64 (string)
  "The octets that STRING encodes in base 64, with either set of digits, and with or
without padding."
  (let ((missing (mod (- (length string)) 4)))
    ;; Padding is all there or not at all.
    (unless (and (plusp missing) (find #\= string))
      (handler-case (cl-base64:base64-string-to-usb8-array
                     (concatenate 'simple-string
                                  (substitute #\+ #\- (substitute #\/ #\_ string))
                                  (make-string missing :initial-element #\=))
                     :whitespace :error)
        (cl-base64:base64-error () nil)))))

;;; Parts of times

(defun parse-digits (string start count)
  "The number that COUNT ASCII digits at START in STRING make, or NIL."
  (let ((end (+ start count)))
    (and (<= end (length string))
         (= end (digits-end string start end))
         (parse-integer string :start start :end end))))

(defun parse-fraction (string start)
  "The nanoseconds in a fraction of a second at START in STRING, which may be missing,
and where it ends.  Returns NIL if it has no digits or more than nine."
  (if (and (< start (length string)) (char= (char string start) #\.))
      (let* ((end (digits-end string (1+ start) (length string)))
             (count (- end start 1)))
        (and (<= 1 count 9)
             (values (* (parse-digits string (1+ start) count) (expt 10 (- 9 count))) end)))
      (values 0 start)))

(defun write-fraction (nanoseconds stream)
  "Write NANOSECONDS as a fraction of a second with 0, 3, 6 or 9 digits."
  (multiple-value-bind (digits divisor)
      (cond ((zerop nanoseconds) (values 0 1))
            ((zerop (mod nanoseconds 1000000)) (values 3 1000000))
            ((zerop (mod nanoseconds 1000)) (values 6 1000))
            (t (values 9 1)))
    (when (plusp digits)
      (format stream ".~V,'0D" digits (/ nanoseconds divisor)))))

;;; Timestamps.  The calendar is the Gregorian one for every year, which the
;;; standard's universal times don't reach.

(defun leap-year-p (year)
  "True if YEAR has a February 29."
  (and (zerop (mod year 4))
       (or (plusp (mod year 100)) (zerop (mod year 400)))))

(defun month-days (year month)
  "How many days MONTH of YEAR has."
  (if (and (= month 2) (leap-year-p year))
      29
      (aref #(31 28 31 30 31 30 31 31 30 31 30 31) (1- month))))

(defun days-before (year)
  "The days from the first of the year 1 to the first of YEAR."
  (let ((years (1- year)))
    (+ (* 365 years) (floor years 4) (- (floor years 100)) (floor years 400))))

(defun date-days (year month day)
  "The days from the first of the year 1 to a date."
  (+ (days-before year)
     (loop for earlier from 1 below month
           sum (month-days year earlier))
     (1- day)))

(defun days-date (days)
  "The year, month and day that are DAYS after the first of the year 1."
  (let ((year (1+ (floor days 366))))
    (loop while (<= (days-before (1+ year)) days)
          do (incf year))
    (loop with rest = (- days (days-before year))
          for month from 1
          for count = (month-days year month)
          when (< rest count)
            return (values year month (1+ rest))
          do (decf rest count))))

(defun parse-offset (string start)
  "The seconds that the time zone at START in STRING, up to its end, is ahead of UTC."
  (let ((sign (and (< start (length string)) (char string start)))
        (rest (- (length string) start)))
    (cond ((and (eql sign #\Z) (= rest 1)) 0)
          ((and (member sign '(#\+ #\-)) (= rest 6) (char= (char string (+ start 3)) #\:))
           (let ((hours (parse-digits string (+ start 1) 2))
                 (minutes (parse-digits string (+ start 4) 2)))
             (and hours minutes (< hours 24) (< minutes 60)
                  (* (if (char= sign #\+) 60 -60) (+ (* 60 hours) minutes))))))))

(defun parse-timestamp (string)
  "The seconds since the start of 1970 and the nanoseconds of STRING, a time as RFC
3339 writes it, such as 1972-01-01T10:00:20.021Z."
  (when (and (> (length string) 19)
             (loop for (position char) in '((4 #\-) (7 #\-) (10 #\T) (13 #\:) (16 #\:))
                   always (char= (char string position) char)))
    (destructuring-bind (year month day hour minute second)
        (loop for (position count) in '((0 4) (5 2) (8 2) (11 2) (14 2) (17 2))
              collect (or (parse-digits string position count) (return-from parse-timestamp nil)))
      (multiple-value-bind (nanoseconds end) (parse-fraction string 19)
        (let ((offset (and end (parse-offset string end))))
          (when (and offset (plusp year) (<= 1 month 12) (<= 1 day (month-days year month))
                     (< hour 24) (< minute 60) (< second 60))
            (values (+ (* 86400 (date-days year month day)) (* 3600 hour) (* 60 minute) second
                       (- offset) +minimum-timestamp+)
                    nanoseconds)))))))

(defun write-timestamp (seconds nanoseconds stream)
  "Write the time SECONDS and NANOSECONDS after the start of 1970, as PARSE-TIMESTAMP
reads it."
  (multiple-value-bind (days rest) (floor (- seconds +minimum-timestamp+) 86400)
    (multiple-value-bind (year month day) (days-date days)
      (format stream "~4,'0D-~2,'0D-~2,'0DT~2,'0D:~2,'0D:~2,'0D" year month day
              (floor rest 3600) (mod (floor rest 60) 60) (mod rest 60))
      (write-fraction nanoseconds stream)
      (write-char #\Z stream))))

;;; Durations

(defun parse-duration (string)
  "The seconds and nanoseconds of STRING, such as 1.5s."
  (let* ((negative-p (and (plusp (length string)) (char= (char string 0) #\-)))
         (start (if negative-p 1 0))
         (end (digits-end string start (length string))))
    ;; No duration has more than twelve digits before its point.
    (when (<= 1 (- end start) 12)
      (multiple-value-bind (nanoseconds fraction-end) (parse-fraction string end)
        (when (and fraction-end (= (1+ fraction-end) (length string))
                   (char= (char string fraction-end) #\s))
          (let ((seconds (parse-digits string start (- end start))))
            (if negative-p
                (values (- seconds) (- nanoseconds))
                (values seconds nanoseconds))))))))

(defun write-duration (seconds nanoseconds stream)
  "Write SECONDS and NANOSECONDS as PARSE-DURATION reads them."
  (when (or (minusp seconds) (minusp nanoseconds))
    (write-char #\- stream))
  (format stream "~D" (abs seconds))
  (write-fraction (abs nanoseconds) stream)
  (write-char #\s stream))

;;; Field masks

(defun camel-path (path)
  "PATH with its names in lowerCamelCase, or NIL if SNAKE-PATH wouldn't give it back."
  (let ((camel (with-output-to-string (out)
                 (loop with up-p = nil
                       for char across path
                       do (cond ((char= char #\_) (setf up-p t))
                                (t (write-char (if up-p (char-upcase char) char) out)
                                   (setf up-p nil)))))))
    (and (equal path (snake-path camel)) camel)))

(defun snake-path (path)
  "PATH, whose names are in lowerCamelCase, with underscores, or NIL if it is empty or
has another character than ASCII letters, digits and dots."
  (and (string/= path "")
       (every (lambda (char)
                (or (char<= #\a char #\z) (char<= #\A char #\Z) (ascii-digit-p char) (char= char #\.)))
              path)
       (with-output-to-string (out)
         (loop for char across path
               do (when (char<= #\A char #\Z)
                    (write-char #\_ out))
                  (write-char (char-downcase char) out)))))
