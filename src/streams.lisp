;;;; src/streams.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; Streams.  A message is read into memory first and decoded there, so that there is
;;; one decoder and one set of checks.  Memory grows only as the stream delivers, never by
;;; what a length claims.  A message is written once it has been encoded, so one that
;;; can't be encoded leaves nothing behind.

(defconstant +first-chunk+ 4096
  "How many elements are asked of a stream first.")

(defun check-size-limit (max-size)
  "Return how many elements to read at most by MAX-SIZE, an integer or NIL for no limit: no
more than fit in a vector with one to spare."
  (check-type max-size (or null (integer 0)))
  (min (or max-size array-dimension-limit) (- array-dimension-limit 2)))

(defun fail-size (limit)
  "Signal LIMIT-EXCEEDED: a stream has, or says that it has, more than LIMIT."
  (error 'limit-exceeded :kind :size :limit limit :position 0))

(defun read-elements (stream element-type count limit)
  "Read COUNT elements from STREAM, or if that is NIL all up to its end, into a vector of
ELEMENT-TYPE.  Returns the vector, which may be longer, and how many were read: fewer
than COUNT if the stream ended.  Signals LIMIT-EXCEEDED if that is more than LIMIT."
  (when (and count (> count limit))
    (fail-size limit))
  ;; Without a count, one element beyond the limit shows that there are too many.
  (let* ((wanted (or count (1+ limit)))
         (elements (make-array (min wanted +first-chunk+) :element-type element-type))
         (filled 0))
    (loop
      (let ((end (read-sequence elements stream :start filled)))
        (cond ((or (< end (length elements)) (= end wanted))
               (when (> end limit)
                 (fail-size limit))
               (return (values elements end)))
              (t (let ((longer (make-array (min wanted (* 2 end)) :element-type element-type)))
                   (replace longer elements)
                   (setf elements longer
                         filled end))))))))

;;; The binary format

(defun read-stream-length (stream)
  "Read from STREAM the length in front of a message, or return NIL if it is at its end."
  (loop with length = 0
        for position from 0
        for octet = (read-byte stream nil)
        do (cond ((and (null octet) (zerop position)) (return nil))
                 ((null octet) (error 'truncated-input :position position))
                 ;; As in READ-VARINT, a tenth octet has room for one bit.
                 ((and (= position 9) (> octet 1)) (error 'invalid-varint :position 0))
                 (t (setf length (logior length (ash (logand octet #x7F) (* 7 position))))
                    (when (< octet #x80)
                      (return length))))))

(defun read-message (class stream &key length (max-size +default-max-size+)
                                       (max-depth +default-max-depth+)
                                       (unknown-fields :keep) strict-utf-8 (check-required t))
  "The message of CLASS, a message class or its name, that the next LENGTH octets of STREAM,
a binary input stream, encode, or if LENGTH is NIL all up to its end.  Signals a
DECODE-ERROR if they aren't a valid encoding, or fewer than LENGTH.

MAX-SIZE is the most octets to read, or NIL for no limit.  A LENGTH over it is an error
before anything is read, and memory is used only for octets that have arrived.  The other
arguments are as for DECODE-MESSAGE."
  (check-type length (or null (integer 0)))
  (let ((class (find-message-class class)))
    (multiple-value-bind (octets end)
        (read-elements stream 'octet length (check-size-limit max-size))
      (when (and length (< end length))
        (error 'truncated-input :position end))
      (decode-message class octets :end end :max-size nil :max-depth max-depth
                                   :unknown-fields unknown-fields :strict-utf-8 strict-utf-8
                                   :check-required check-required))))

(defun read-delimited-message (class stream &key (max-size +default-max-size+)
                                                 (max-depth +default-max-depth+)
                                                 (unknown-fields :keep) strict-utf-8
                                                 (check-required t))
  "The next message of CLASS, a message class or its name, in STREAM, a binary input stream
of messages that each have their length in front.  Returns NIL if the stream ends before
the length.  Signals TRUNCATED-INPUT if it ends later.

MAX-SIZE limits the length of the message, and the other arguments are as for
DECODE-MESSAGE.  A message that can't be decoded has been read from the stream, unless
it is truncated or too long, so the next one can be read."
  (let* ((class (find-message-class class))
         (length (read-stream-length stream)))
    (and length
         (read-message class stream :length length :max-size max-size :max-depth max-depth
                                    :unknown-fields unknown-fields :strict-utf-8 strict-utf-8
                                    :check-required check-required))))

(defun write-message (message stream &key max-size (max-depth +default-max-depth+)
                                          (check-required t))
  "Write MESSAGE to STREAM, a binary output stream, and return it.  The other arguments, and
the errors, are those of ENCODE-MESSAGE.  After an error, nothing has been written."
  (write-sequence (encode-message message :max-size max-size :max-depth max-depth
                                          :check-required check-required)
                  stream)
  message)

(defun write-delimited-message (message stream &key max-size (max-depth +default-max-depth+)
                                                    (check-required t))
  "Write MESSAGE to STREAM, a binary output stream, with its length in front, and return it.
READ-DELIMITED-MESSAGE reads it.  The other arguments, and the errors, are those of
ENCODE-MESSAGE.  After an error, nothing has been written."
  (let ((octets (encode-message message :max-size max-size :max-depth max-depth
                                        :check-required check-required))
        (writer (make-octet-writer)))
    (write-varint writer (length octets))
    (write-sequence (writer-result writer) stream)
    (write-sequence octets stream)
    message))

;;; JSON and the text format

(defun read-stream-text (stream max-size)
  "Everything up to the end of STREAM, a character input stream, as a string of at most
MAX-SIZE characters, unless that is NIL."
  (multiple-value-bind (characters end)
      (read-elements stream 'character nil (check-size-limit max-size))
    (subseq characters 0 end)))

(defun read-json (class stream &key (max-size +default-max-size+) (max-depth +default-max-depth+)
                                    (unknown-fields :error) (check-required t))
  "The message of CLASS, a message class or its name, that the characters up to the end of
STREAM, a character input stream, stand for in Google's ProtoJSON format.  MAX-SIZE is the
most characters to read, or NIL for no limit.  The other arguments, and the errors, are
those of DECODE-JSON."
  (let ((class (find-message-class class)))
    (decode-json class (read-stream-text stream max-size)
                 :max-size nil :max-depth max-depth :unknown-fields unknown-fields
                 :check-required check-required)))

(defun read-text (class stream &key (max-size +default-max-size+) (max-depth +default-max-depth+)
                                    (unknown-fields :error) (check-required t))
  "The message of CLASS, a message class or its name, that the characters up to the end of
STREAM, a character input stream, stand for in Google's text format.  MAX-SIZE is the most
characters to read, or NIL for no limit.  The other arguments, and the errors, are those of
DECODE-TEXT."
  (let ((class (find-message-class class)))
    (decode-text class (read-stream-text stream max-size)
                 :max-size nil :max-depth max-depth :unknown-fields unknown-fields
                 :check-required check-required)))

(defun write-json (message stream &key (max-depth +default-max-depth+) (check-required t)
                                       defaults numeric-enums schema-names)
  "Write MESSAGE to STREAM, a character output stream, as JSON, and return it.  The other
arguments, and the errors, are those of ENCODE-JSON.  After an error, nothing has been
written."
  (write-string (encode-json message :max-depth max-depth :check-required check-required
                                     :defaults defaults :numeric-enums numeric-enums
                                     :schema-names schema-names)
                stream)
  message)

(defun write-text (message stream &key (max-depth +default-max-depth+) (check-required t)
                                       single-line unknown-fields)
  "Write MESSAGE to STREAM, a character output stream, in Google's text format, and return
it.  The other arguments, and the errors, are those of ENCODE-TEXT.  After an error,
nothing has been written."
  (write-string (encode-text message :max-depth max-depth :check-required check-required
                                     :single-line single-line :unknown-fields unknown-fields)
                stream)
  message)
