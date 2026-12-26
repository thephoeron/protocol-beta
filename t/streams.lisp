;;;; t/streams.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta-test)

;;; Messages from and to streams.

(defsuite streams :parent all
  :documentation "The binary format, JSON and the text format on streams.")

(defun call-with-octets (function octets)
  "Call FUNCTION with an input stream of OCTETS, from a file."
  (call-with-directory
   (lambda (directory)
     (let ((path (uiop:subpathname directory "octets")))
       (with-open-file (out path :direction :output :element-type '(unsigned-byte 8))
         (write-sequence octets out))
       (with-open-file (in path :element-type '(unsigned-byte 8))
         (funcall function in))))))

(defun written-octets (function)
  "What FUNCTION writes to the binary output stream it is called with."
  (call-with-directory
   (lambda (directory)
     (let ((path (uiop:subpathname directory "octets")))
       (with-open-file (out path :direction :output :element-type '(unsigned-byte 8))
         (funcall function out))
       (file-octets path)))))

(defun error-facts (function)
  "The type of the DECODE-ERROR that calling FUNCTION signals and its position, or what
FUNCTION returned."
  (handler-case (funcall function)
    (protocol-beta:decode-error (condition)
      (list (type-of condition) (protocol-beta:decode-error-position condition)))))

(defun read-problem (octets &rest arguments)
  "What ERROR-FACTS says of READ-MESSAGE with a stream of OCTETS and ARGUMENTS."
  (call-with-octets (lambda (stream)
                      (error-facts (lambda ()
                                     (apply #'protocol-beta:read-message 'sample stream arguments))))
                    octets))

(deftest streams-hold-messages
    (:suite streams :claim "A message is read up to the end of a stream or of a given length, and written as its octets")
  (let* ((message (make-instance 'sample :int32 5 :text "abc"))
         (octets (protocol-beta:encode-message message)))
    (expect (equalp octets (written-octets
                            (lambda (stream)
                              (expect (eq message (protocol-beta:write-message message stream)))))))
    (expect (same-message-p message (call-with-octets
                                     (lambda (stream) (protocol-beta:read-message 'sample stream))
                                     octets)))
    (call-with-octets (lambda (stream)
                        (expect (same-message-p message (protocol-beta:read-message
                                                         'sample stream :length (length octets))))
                        (expect (same-message-p (make-instance 'sample)
                                                (protocol-beta:read-message 'sample stream :length 0)))
                        (expect-equal 77 (read-byte stream)))
                      (concatenate 'vector octets #(77)))
    (expect (same-message-p (make-instance 'sample) (read-problem #())))
    ;; Lengths around those at which the vector grows
    (dolist (size '(4088 4090 4091 4092 4093 4094 8184 8185 8186 8187 20000))
      (let ((message (make-instance 'sample :raw (make-array size :element-type '(unsigned-byte 8)
                                                                  :initial-element 7))))
        (call-with-octets (lambda (stream)
                            (expect (same-message-p message (protocol-beta:read-message 'sample stream))
                                    (princ-to-string size)))
                          (protocol-beta:encode-message message))))
    (call-with-octets (lambda (stream)
                        (protocol-beta:read-message 'sample stream :length 5000)
                        (expect-equal 78 (read-byte stream)))
                      (concatenate 'vector (octets 130 1 132 39) (make-array 4996 :initial-element 7)
                                   #(78 79 80)))))

(deftest streams-have-limits
    (:suite streams :claim "A stream is read up to a limit, and memory is used for what arrives, not for what a length says")
  (let ((octets (octets 18 3 97 98 99)))
    (expect-equal '(protocol-beta:limit-exceeded 0) (read-problem octets :max-size 4))
    (expect-equal '(protocol-beta:limit-exceeded 0) (read-problem octets :max-size 0))
    (expect-equal '(protocol-beta:limit-exceeded 0) (read-problem octets :max-size 4 :length 5))
    (expect-equal '(protocol-beta:truncated-input 5) (read-problem octets :length 6))
    ;; No Lisp has room for these.
    (expect-equal '(protocol-beta:truncated-input 5)
                  (read-problem octets :length (- array-dimension-limit 2) :max-size nil))
    (expect-equal '(protocol-beta:limit-exceeded 0)
                  (read-problem octets :length (expt 10 30) :max-size nil))
    (dolist (options '((:max-size 5) (:max-size nil) (:max-size 5 :length 5) (:max-size nil :length 5)))
      (expect-equal "abc" (text (apply #'read-problem octets options)) :description (princ-to-string options)))
    (expect-equal '(protocol-beta:truncated-input 2) (read-problem (octets 18 4 97)))
    (expect-equal '(protocol-beta:limit-exceeded 2) (read-problem (octets 26 0) :max-depth 0))
    (expect-equal '(protocol-beta:unknown-field 0)
                  (read-problem (octets 160 6 1) :unknown-fields :error))
    (expect-equal '(protocol-beta:invalid-utf-8 2)
                  (read-problem (octets 154 1 1 255) :strict-utf-8 t))
    (expect-signals type-error (read-problem octets :length -1))
    (expect-signals type-error (read-problem octets :max-size 1.5))))

(deftest streams-of-messages
    (:suite streams :claim "Messages with their lengths in front are read one by one up to the end, which isn't inside one")
  (let* ((messages (list (make-instance 'sample :int32 1) (make-instance 'sample)
                         (make-instance 'sample :raw (make-array 300 :element-type '(unsigned-byte 8)
                                                                     :initial-element 9))))
         (octets (written-octets (lambda (stream)
                                   (dolist (message messages)
                                     (expect (eq message (protocol-beta:write-delimited-message
                                                          message stream))))))))
    (expect (equalp (octets 2 8 1 0 176 2 130 1 172 2 9) (subseq octets 0 11)))
    (flet ((read-all (octets)
             (call-with-octets
              (lambda (stream)
                (loop for message = (error-facts
                                     (lambda () (protocol-beta:read-delimited-message
                                                 'sample stream :max-size 304)))
                      while message
                      collect message
                      until (consp message)))
              octets)))
      (expect (every #'same-message-p messages (read-all octets)))
      (expect-equal 3 (length (read-all octets)))
      (loop for (end count position) in '((0 0) (1 1 0) (2 1 1) (3 1) (4 2) (5 3 1) (6 3 0) (10 3 4))
            for results = (read-all (subseq octets 0 end))
            do (expect-equal count (length results) :description (princ-to-string end))
               (expect-equal (and position (list 'protocol-beta:truncated-input position))
                             (find-if #'consp results) :description (princ-to-string end)))
      ;; One that is too long, and lengths of more than 64 bits
      (expect-equal '((protocol-beta:limit-exceeded 0)) (read-all (octets 177 2)))
      (expect-equal '((protocol-beta:limit-exceeded 0))
                    (read-all (octets 255 255 255 255 255 255 255 255 255 1)))
      (expect-equal '((protocol-beta:invalid-varint 0))
                    (read-all (octets 255 255 255 255 255 255 255 255 255 2)))
      (expect-equal '((protocol-beta:truncated-input 3)) (read-all (octets 255 255 255))))))

(deftest streams-go-on-after-an-error
    (:suite streams :claim "After a message that can't be decoded, the next one can be read")
  (call-with-octets
   (lambda (stream)
     (flet ((next (&rest arguments)
              (error-facts (lambda ()
                             (apply #'protocol-beta:read-delimited-message 'sample stream arguments)))))
       (expect-equal '(protocol-beta:invalid-tag 0) (next))
       (expect-equal '(protocol-beta:limit-exceeded 2) (next :max-depth 0))
       (expect-equal '(protocol-beta:unknown-field 0) (next :unknown-fields :error))
       (expect-equal '(protocol-beta:invalid-utf-8 2) (next :strict-utf-8 t))
       (expect-equal 5 (int32 (next)))
       (expect-equal nil (next))))
   (octets 2 0 0  2 26 0  3 160 6 1  4 154 1 1 255  2 8 5)))

(deftest failed-writes-write-nothing
    (:suite streams :claim "A message that can't be encoded leaves nothing in a stream, in any format")
  (let ((wrong (make-instance 'sample :int32 1 :text 5))
        (good (make-instance 'sample :int32 1 :inner (make-instance 'sample))))
    (dolist (write (list #'protocol-beta:write-message #'protocol-beta:write-delimited-message))
      (loop for (message . options) in `((,wrong) (,good :max-size 3) (,good :max-depth 0))
            do (expect-equal 0 (length (written-octets
                                        (lambda (stream)
                                          (expect-signals protocol-beta:encode-error
                                              (apply write message stream options))))))))
    (dolist (write (list #'protocol-beta:write-json #'protocol-beta:write-text))
      (loop for (message . options) in `((,wrong) (,good :max-depth 0))
            do (expect-equal "" (with-output-to-string (stream)
                                  (expect-signals protocol-beta:encode-error
                                      (apply write message stream options))))))))

(defclass partial-on-stream (protocol-beta:message)
  ((needed :number 1 :field-type :int32 :label :required))
  (:metaclass protocol-beta:message-class)
  (:documentation "A message that isn't whole without its field."))

(deftest required-fields-on-streams
    (:suite streams :claim "Every function on streams looks for required fields unless told not to")
  (let ((partial (make-instance 'partial-on-stream)))
    (loop for (read write call-with) in `((,#'protocol-beta:read-message ,#'protocol-beta:write-message octets)
                                          (,#'protocol-beta:read-delimited-message
                                           ,#'protocol-beta:write-delimited-message octets)
                                          (,#'protocol-beta:read-json ,#'protocol-beta:write-json text)
                                          (,#'protocol-beta:read-text ,#'protocol-beta:write-text text))
          do (flet ((write-to (stream &rest options)
                      (apply write partial stream options))
                    (read-from (stream &rest options)
                      (error-facts (lambda () (apply read 'partial-on-stream stream options)))))
               (expect-signals protocol-beta:encode-error (write-to (make-broadcast-stream)))
               (if (eq call-with 'octets)
                   (let ((octets (written-octets (lambda (stream) (write-to stream :check-required nil)))))
                     (expect-equal 'protocol-beta:missing-field
                                   (first (call-with-octets #'read-from octets)))
                     (expect (same-message-p partial (call-with-octets
                                                      (lambda (stream) (read-from stream :check-required nil))
                                                      octets))))
                   (let ((text (with-output-to-string (stream) (write-to stream :check-required nil))))
                     (expect-equal 'protocol-beta:missing-field
                                   (first (with-input-from-string (stream text) (read-from stream))))
                     (expect (same-message-p partial (with-input-from-string (stream text)
                                                       (read-from stream :check-required nil))))))))))

(deftest json-and-text-on-streams
    (:suite streams :claim "JSON and the text format are read from streams of characters, with the limits and choices of their other functions")
  (let ((message (make-instance 'json-sample :small 1 :kinds '(:one) :text "ab")))
    (loop for (read write encode options)
            in `((,#'protocol-beta:read-json ,#'protocol-beta:write-json ,#'protocol-beta:encode-json
                  (() (:defaults t) (:numeric-enums t) (:schema-names t)))
                 (,#'protocol-beta:read-text ,#'protocol-beta:write-text ,#'protocol-beta:encode-text
                  (() (:single-line t))))
          do (dolist (options options)
               (let* ((expected (apply encode message options))
                      (size (length expected)))
                 (expect-equal expected (with-output-to-string (stream)
                                          (expect (eq message (apply write message stream options)))))
                 (flet ((result (&rest options)
                          (with-input-from-string (stream expected)
                            (error-facts (lambda () (apply read 'json-sample stream options))))))
                   (expect (typep (result) 'json-sample))
                   (expect (typep (result :max-size size) 'json-sample))
                   (expect (typep (result :max-size nil) 'json-sample))
                   (expect-equal '(protocol-beta:limit-exceeded 0) (result :max-size (1- size))))))
             ;; More than is read at first
             (let* ((long (make-instance 'json-sample :text (make-string 9000 :initial-element #\a)))
                    (text (funcall encode long)))
               (expect (same-message-p long (with-input-from-string (stream text)
                                              (funcall read 'json-sample stream))))))
    ;; What the decoder has against a text is said at the same place.
    (flet ((result (read text &rest options)
             (with-input-from-string (stream text)
               (handler-case (progn (apply read 'json-sample stream options) nil)
                 (protocol-beta:decode-error (condition) (princ-to-string condition))))))
      (dolist (text '("{\"small\":}" "{\"other\":[[1]]}" "{\"byNumber\":{\"1\":{}}}" "{} x"))
        (dolist (options '(() (:unknown-fields :discard) (:max-depth 1)))
          (expect-equal (handler-case (progn (apply #'protocol-beta:decode-json 'json-sample text options) nil)
                          (protocol-beta:decode-error (condition) (princ-to-string condition)))
                        (apply #'result #'protocol-beta:read-json text options)
                        :description text)))
      (dolist (text '("small: x" "other { a { } }" "by_number { value { } }"))
        (dolist (options '(() (:unknown-fields :discard) (:max-depth 1)))
          (expect-equal (handler-case (progn (apply #'protocol-beta:decode-text 'json-sample text options) nil)
                          (protocol-beta:decode-error (condition) (princ-to-string condition)))
                        (apply #'result #'protocol-beta:read-text text options)
                        :description text))))))
