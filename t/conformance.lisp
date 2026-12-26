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
     "PROTOBUF-TEST-MESSAGES.EDITIONS" "TEST-ALL-TYPES-EDITION2023"))
  "Each message type that the runner asks for and the library supports: its full
name, its file, and the names of its package and class.")

(defun load-google (file package)
  "Load Google's schema FILE, whose Lisp package is called PACKAGE, unless it is loaded."
  (unless (find-package package)
    (protocol-beta:load-schema file :directories (list (data-file "google/")))))

(defun load-conformance-types ()
  "Load what ANSWER-REQUEST needs."
  (load-google "conformance/conformance.proto" "CONFORMANCE")
  (loop for (nil file package) in *conformance-types*
        do (load-google file package)))

(defun conformance-name (name)
  "The symbol NAME of the package of the runner's own messages."
  (find-name name "CONFORMANCE"))

(defun judge-payload (request)
  "The kind of answer to REQUEST, as the name of a field of ConformanceResponse, and
its value."
  (let ((type (assoc (funcall (conformance-name "MESSAGE-TYPE") request) *conformance-types*
                     :test #'string=)))
    (cond ((null type)
           (values "SKIPPED" "The library doesn't have this message type's edition yet."))
          ((not (and (eq (protocol-beta:oneof-case request (conformance-name "PAYLOAD"))
                         (conformance-name "PROTOBUF-PAYLOAD"))
                     (eq (funcall (conformance-name "REQUESTED-OUTPUT-FORMAT") request)
                         :protobuf)))
           (values "SKIPPED" "The library doesn't have this format yet."))
          (t
           (destructuring-bind (package class) (cddr type)
             (handler-case
                 (values "PROTOBUF-PAYLOAD"
                         (protocol-beta:encode-message
                          (protocol-beta:decode-message
                           (find-name class package)
                           (funcall (conformance-name "PROTOBUF-PAYLOAD") request))))
               (protocol-beta:decode-error (condition)
                 (values "PARSE-ERROR" (princ-to-string condition)))
               (protocol-beta:encode-error (condition)
                 (values "SERIALIZE-ERROR" (princ-to-string condition)))))))))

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
  "True if ANSWER, a ConformanceResponse as octets, says that this Lisp doesn't have a
character of the request."
  (search (map 'vector #'char-code "This Lisp has no characters above U+FFFF") answer))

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
      (expect-equal (if (> char-code-limit #x10000) 0 8) unsupported)
      (expect (> count 2800) (format nil "~D requests" count)))))
