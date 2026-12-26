;;;; t/conformance.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta-test)

;;; Google's conformance suite.  Its runner, a C++ program, sends requests to a
;;; program under test and judges the answers.  ANSWER-REQUEST is the heart of
;;; that program, which is t/tools/conformance-testee.lisp.  A CI job runs both
;;; and saves each request with the answer that the runner accepted; the test here
;;; gives the saved requests to this Lisp and compares, with no C++.

(defsuite conformance :parent all
  :documentation "Google's conformance suite, replayed.")

(defparameter *conformance-types*
  '(("protobuf_test_messages.proto2.TestAllTypesProto2"
     "google/protobuf/test_messages_proto2.proto"
     "PROTOBUF-TEST-MESSAGES.PROTO2" "TEST-ALL-TYPES-PROTO2")
    ("protobuf_test_messages.proto3.TestAllTypesProto3"
     "google/protobuf/test_messages_proto3.proto"
     "PROTOBUF-TEST-MESSAGES.PROTO3" "TEST-ALL-TYPES-PROTO3")
    ("protobuf_test_messages.editions.proto2.TestAllTypesProto2"
     "editions/golden/test_messages_proto2_editions.proto"
     "PROTOBUF-TEST-MESSAGES.EDITIONS.PROTO2" "TEST-ALL-TYPES-PROTO2")
    ("protobuf_test_messages.editions.proto3.TestAllTypesProto3"
     "editions/golden/test_messages_proto3_editions.proto"
     "PROTOBUF-TEST-MESSAGES.EDITIONS.PROTO3" "TEST-ALL-TYPES-PROTO3")
    ("protobuf_test_messages.editions.TestAllTypesEdition2023"
     "conformance/test_protos/test_messages_edition2023.proto"
     "PROTOBUF-TEST-MESSAGES.EDITIONS" "TEST-ALL-TYPES-EDITION2023")
    ("protobuf_test_messages.editions.TestAllTypesEdition2026"
     "conformance/test_protos/test_messages_edition2026.proto"
     "PROTOBUF-TEST-MESSAGES.EDITIONS" "TEST-ALL-TYPES-EDITION2026"))
  "Each message type that the runner asks for and the library supports: its full
name, its file, and the names of its package and class.")

(defun load-google (file package class)
  "Load Google's schema FILE unless CLASS, the name of one of its classes, is in PACKAGE."
  (unless (and (find-package package) (find-symbol class package))
    (protocol-beta:load-schema file :directories (list (data-file "google/")))))

(defun load-conformance-types ()
  "Load what ANSWER-REQUEST needs."
  (load-google "conformance/conformance.proto" "CONFORMANCE" "CONFORMANCE-REQUEST")
  (loop for (nil file package class) in *conformance-types*
        do (load-google file package class)))

(defun conformance-name (name)
  "The symbol NAME of the package of the runner's own messages."
  (find-name name "CONFORMANCE"))

(defun payload-format (request)
  "The format of the message in REQUEST, as a value of the enum WireFormat."
  (rest (assoc (protocol-beta:oneof-case request (conformance-name "PAYLOAD"))
               '(("PROTOBUF-PAYLOAD" . :protobuf) ("JSON-PAYLOAD" . :json)
                 ("JSPB-PAYLOAD" . :jspb) ("TEXT-PAYLOAD" . :text-format))
               :test #'string=)))

(defun read-payload (request class)
  "The message of CLASS in REQUEST."
  (ecase (payload-format request)
    (:protobuf (protocol-beta:decode-message class (funcall (conformance-name "PROTOBUF-PAYLOAD")
                                                            request)))
    (:json (protocol-beta:decode-json
            class (funcall (conformance-name "JSON-PAYLOAD") request)
            :unknown-fields (if (eq (funcall (conformance-name "TEST-CATEGORY") request)
                                    :json-ignore-unknown-parsing-test)
                                :discard
                                :error)))
    (:text-format (protocol-beta:decode-text
                   class (funcall (conformance-name "TEXT-PAYLOAD") request)))))

(defun write-payload (request message)
  "The name of the field of ConformanceResponse for MESSAGE in the format that REQUEST
asks for, and its value."
  (ecase (funcall (conformance-name "REQUESTED-OUTPUT-FORMAT") request)
    (:protobuf (values "PROTOBUF-PAYLOAD" (protocol-beta:encode-message message)))
    (:json (values "JSON-PAYLOAD" (protocol-beta:encode-json message)))
    (:text-format
     (values "TEXT-PAYLOAD"
             (protocol-beta:encode-text
              message :unknown-fields (funcall (conformance-name "PRINT-UNKNOWN-FIELDS")
                                               request))))))

(defun judge-payload (request)
  "The kind of answer to REQUEST, as the name of a field of ConformanceResponse, and
its value."
  (let ((type (assoc (funcall (conformance-name "MESSAGE-TYPE") request) *conformance-types*
                     :test #'string=)))
    (cond ((null type)
           (values "SKIPPED" "The library doesn't have this message type's edition yet."))
          ((or (eq (payload-format request) :jspb)
               (eq (funcall (conformance-name "REQUESTED-OUTPUT-FORMAT") request) :jspb))
           (values "SKIPPED" "JSPB is a format of Google's own."))
          (t
           (destructuring-bind (package class) (cddr type)
             (handler-case (write-payload request (read-payload request (find-name class package)))
               ;; Only the kind of error, because the rest can differ from one
               ;; Lisp to another.
               (protocol-beta:decode-error (condition)
                 (values "PARSE-ERROR" (symbol-name (type-of condition))))
               (protocol-beta:encode-error (condition)
                 (values "SERIALIZE-ERROR" (symbol-name (type-of condition))))))))))

(defun answer-request (octets)
  "The answer, as octets, to the ConformanceRequest that OCTETS encode."
  (let ((response (make-instance (conformance-name "CONFORMANCE-RESPONSE"))))
    (multiple-value-bind (field value)
        (judge-payload (protocol-beta:decode-message
                        (conformance-name "CONFORMANCE-REQUEST") octets))
      (setf (slot-value response (conformance-name field)) value))
    (protocol-beta:encode-message response)))

(defun read-frame (stream)
  "The next octets of STREAM after their length, in four octets from the lowest, or
NIL at its end."
  (let ((length (loop for position from 0 below 32 by 8
                      for octet = (read-byte stream (plusp position) nil)
                      while octet
                      sum (ash octet position) into sum
                      finally (return (and octet sum)))))
    (when length
      (let ((octets (make-array length :element-type '(unsigned-byte 8))))
        (unless (= (read-sequence octets stream) length)
          (error "The stream ends inside a frame."))
        octets))))

(defun write-frame (octets stream)
  "Write OCTETS to STREAM after their length."
  (loop for position from 0 below 32 by 8
        do (write-byte (ldb (byte 8 position) (length octets)) stream))
  (write-sequence octets stream)
  (finish-output stream))

(defun unsupported-p (answer)
  "True if ANSWER, a ConformanceResponse as octets, refuses a request because this Lisp
doesn't have a character of it."
  (flet ((says-p (name)
           (search (map 'vector #'char-code name) answer)))
    (or (says-p "UNSUPPORTED-CHARACTER")
        ;; A string that proto2 doesn't verify is octets then, which JSON can't show.
        (and (<= char-code-limit #x10000) (says-p "ENCODE-ERROR")))))

(deftest conformance-requests-replay
    (:suite conformance :claim "Every saved request of Google's conformance suite gets the answer that its runner accepted, but for those with characters that this Lisp doesn't have")
  (load-conformance-types)
  (with-open-file (stream (data-file "conformance/requests.bin") :element-type '(unsigned-byte 8))
    (let ((count 0) (different 0) (unsupported 0))
      (loop for request = (read-frame stream)
            while request
            do (let ((expected (read-frame stream))
                     (answer (answer-request request)))
                 (incf count)
                 (cond ((equalp expected answer))
                       ((unsupported-p answer) (incf unsupported))
                       ((<= (incf different) 10)
                        (expect (equalp expected answer)
                                (format nil "request ~D: ~S" count request))))))
      (expect-equal 0 different)
      (expect-equal (if (> char-code-limit #x10000) 0 36) unsupported)
      (expect (> count 2800) (format nil "~D requests" count)))))
