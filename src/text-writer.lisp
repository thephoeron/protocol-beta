;;;; src/text-writer.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; What writing JSON and the text format have in common: a stream of characters, and
;;; strings in quotes.

(defstruct (text-writer (:include message-writer) (:conc-name writer-) (:copier nil) (:predicate nil)
                        (:constructor nil))
  "A stream of characters, and whether missing required fields are errors."
  (stream nil :type stream :read-only t)
  (check-required-p t :read-only t))

(defun write-quoted (writer string write-control)
  "Write STRING in quotes.  WRITE-CONTROL, a function of a code and a stream, writes the
escape sequences of control characters.  Signals an ENCODE-ERROR if STRING holds half of a
surrogate pair."
  (unless (whole-surrogates-p string)
    (fail-writing writer string "a string holds half of a surrogate pair"))
  (let ((stream (writer-stream writer)))
    (write-char #\" stream)
    (loop for index from 0 below (length string)
          for char = (char string index)
          for code = (char-code char)
          do (cond ((<= #xD800 code #xDBFF)
                    ;; Where one character can stand for the pair, it does.
                    (incf index)
                    (write-code (+ #x10000 (ash (- code #xD800) 10)
                                   (- (char-code (char string index)) #xDC00))
                                stream))
                   ((or (char= char #\") (char= char #\\))
                    (write-char #\\ stream)
                    (write-char char stream))
                   ((or (< code 32) (= code 127)) (funcall write-control code stream))
                   (t (write-char char stream))))
    (write-char #\" stream)))
