;;;; src/parser.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; The grammar of the .proto language: proto2, proto3 and Editions.  Each
;;; PARSE- function starts at the first token of what it parses and stops after
;;; the last one.  The first thing that is wrong ends the parse with a
;;; SCHEMA-ERROR that says where it is.

(defconstant +max-schema-depth+ 32
  "One more than how deeply messages may nest in a schema, as in protoc.")

(defconstant +max-package-depth+ 100
  "How many parts the name of a package may have.  protoc's limit is the same.")

(defconstant +max-name-length+ 1000
  "The longest full name, in characters.  protoc has no such limit.")

(defconstant +edition-proto2+ 998 "What descriptor.proto numbers proto2.")
(defconstant +edition-proto3+ 999 "What descriptor.proto numbers proto3.")

(defparameter *editions* '(("2023" . 1000) ("2024" . 1001))
  "The editions this version supports.")

(defparameter *later-editions* '("2026")
  "The editions known to exist that this version doesn't support.")

(defparameter *scalar-types*
  '(("double" . :double) ("float" . :float) ("int32" . :int32) ("int64" . :int64)
    ("uint32" . :uint32) ("uint64" . :uint64) ("sint32" . :sint32) ("sint64" . :sint64)
    ("fixed32" . :fixed32) ("fixed64" . :fixed64) ("sfixed32" . :sfixed32)
    ("sfixed64" . :sfixed64) ("bool" . :bool) ("string" . :string) ("bytes" . :bytes))
  "The names of the scalar types.")

(defstruct (parser (:copier nil) (:predicate nil)
                   (:constructor make-parser (file tokens)))
  "Where the parser is in the tokens of FILE, a FILE-DESCRIPTOR."
  (file nil :read-only t)
  (tokens #() :type simple-vector :read-only t)
  (index 0 :type index)
  (depth 0 :type index))

(defun fail-at (file token control &rest arguments)
  "Signal a SCHEMA-ERROR at TOKEN in FILE, with a reason made as FORMAT does."
  (error 'schema-error :file (descriptor-name file)
                       :line (and token (token-line token))
                       :column (and token (token-column token))
                       :reason (apply #'format nil control arguments)))

(defun fail-parsing (parser control &rest arguments)
  "Signal a SCHEMA-ERROR at the token PARSER is at."
  (apply #'fail-at (parser-file parser) (current-token parser) control arguments))

;;; Tokens

(defun current-token (parser)
  "The token PARSER is at."
  (aref (parser-tokens parser) (parser-index parser)))

(defun next-token (parser)
  "Step over the token PARSER is at, and return it.  Stays at the end."
  (let ((token (current-token parser)))
    (unless (eq (token-type token) :end)
      (incf (parser-index parser)))
    token))

(defun at-type-p (parser type)
  "True if PARSER is at a token of TYPE."
  (eq (token-type (current-token parser)) type))

(defun at-p (parser text)
  "True if PARSER is at TEXT: a character for a symbol, a string for a word."
  (let ((token (current-token parser)))
    (if (characterp text)
        (and (eq (token-type token) :symbol) (char= (token-value token) text))
        (and (eq (token-type token) :identifier) (string= (token-value token) text)))))

(defun skip-p (parser text)
  "Step over TEXT if PARSER is at it, and return true if it was."
  (when (at-p parser text)
    (next-token parser)
    t))

(defun expect-text (parser text)
  "Step over TEXT, or fail if PARSER is at anything else.  Returns its token."
  (if (at-p parser text)
      (next-token parser)
      (fail-parsing parser "Expected \"~A\"." text)))

(defun parse-identifier (parser what)
  "Step over an identifier and return it.  WHAT is what to call it in an error."
  (if (at-type-p parser :identifier)
      (token-value (next-token parser))
      (fail-parsing parser "Expected ~A." what)))

(defun parse-text (parser what)
  "Step over one or more strings and return their octets as one vector."
  (unless (at-type-p parser :string)
    (fail-parsing parser "Expected ~A." what))
  (let* ((parts (loop while (at-type-p parser :string)
                      collect (token-value (next-token parser))))
         (octets (make-array (reduce #'+ parts :key #'length) :element-type 'octet))
         (start 0))
    (dolist (part parts octets)
      (replace octets part :start1 start)
      (incf start (length part)))))

(defun parse-characters (parser what)
  "Step over one or more strings of UTF-8 and return them as a string."
  (let* ((token (current-token parser))
         (octets (parse-text parser what)))
    (or (decode-utf-8 octets 0 (length octets))
        (fail-at (parser-file parser) token "This string isn't valid UTF-8."))))

(defun parse-integer-token (parser minimum maximum what)
  "Step over an integer from MINIMUM to MAXIMUM, with a minus sign only if
MINIMUM is negative, and return it."
  (let* ((start (current-token parser))
         (negative-p (and (minusp minimum) (skip-p parser #\-))))
    (unless (at-type-p parser :integer)
      (fail-parsing parser "Expected ~A." what))
    (let* ((magnitude (token-value (next-token parser)))
           (value (if negative-p (- magnitude) magnitude)))
      (unless (<= minimum value maximum)
        (fail-at (parser-file parser) start "Expected ~A from ~D to ~D." what minimum maximum))
      value)))

(defun parse-dotted-name (parser what &optional (leading-dot-p t))
  "Step over a name such as a.b.C and return it, with a leading dot if it has one."
  (with-output-to-string (name)
    (when (and leading-dot-p (skip-p parser #\.))
      (write-char #\. name))
    (write-string (parse-identifier parser what) name)
    (loop while (skip-p parser #\.)
          do (write-char #\. name)
             (write-string (parse-identifier parser "an identifier") name))))

(defun parse-block (parser what function)
  "Step over { and }, calling FUNCTION at each statement between them.  WHAT names
the block in an error."
  (let ((open (expect-text parser #\{)))
    (loop until (skip-p parser #\})
          do (when (at-type-p parser :end)
               (fail-at (parser-file parser) open "This ~A has no closing \"}\"." what))
             (funcall function))))

(defun parse-statements (parser what function)
  "Step over a block as PARSE-BLOCK does, and skip empty statements in it."
  (parse-block parser what (lambda ()
                             (unless (skip-p parser #\;)
                               (funcall function)))))

(defun parse-list (parser close function)
  "Call FUNCTION at each element of a list separated by commas, up to CLOSE."
  (loop
    (funcall function)
    (unless (skip-p parser #\,)
      (return (expect-text parser close)))))

(defun file-syntax (parser)
  "The edition of the file PARSER reads."
  (file-descriptor-edition (parser-file parser)))

(defun editions-p (parser)
  "True if PARSER reads a file that uses Editions."
  (> (file-syntax parser) +edition-proto3+))

(defmacro restore-order (object &rest accessors)
  "Turn round the lists that ACCESSORS read from OBJECT, a variable, which were
collected in reverse."
  `(setf ,@(loop for accessor in accessors
                 append `((,accessor ,object) (nreverse (,accessor ,object))))))

;;; Comments

(defun leading-comment (token)
  "The comment that belongs to the declaration that starts at TOKEN, or NIL."
  (token-comment token))

(defun add-trailing-comment (descriptor token)
  "Take the comment after TOKEN for DESCRIPTOR, if it has none before it."
  (unless (descriptor-comment descriptor)
    (setf (descriptor-comment descriptor) (token-trailing-comment token))))

(defun end-statement (parser descriptor)
  "Step over the semicolon that ends DESCRIPTOR, and take the comment after it."
  (add-trailing-comment descriptor (expect-text parser #\;)))

;;; Options

(defun parse-option-name (parser)
  "Step over the name of an option.  Returns its parts."
  (loop collect (if (skip-p parser #\()
                    (prog1 (list (parse-dotted-name parser "the name of an extension"))
                      (expect-text parser #\)))
                    (parse-identifier parser "the name of an option"))
        while (skip-p parser #\.)))

(defun parse-number (parser)
  "Step over a number, inf or nan, with or without a minus sign.  Returns it as
a LITERAL."
  (let* ((start (current-token parser))
         (negative-p (skip-p parser #\-))
         (token (next-token parser))
         (value (token-value token)))
    (flet ((literal (kind value)
             (make-literal :kind kind :value value :token start)))
      (case (token-type token)
        (:integer (literal :integer (if negative-p (- value) value)))
        (:float (literal :float
                         (cond ((not negative-p) value)
                               ((eq value :infinity) :-infinity)
                               ((zerop value) :-zero)
                               (t (- value)))))
        (:identifier
         (cond ((string-equal value "nan") (literal :float :nan))
               ((member value '("inf" "infinity") :test #'string-equal)
                (literal :float (if negative-p :-infinity :infinity)))
               (t (fail-at (parser-file parser) token "Expected a number."))))
        (t (fail-at (parser-file parser) token "Expected a number."))))))

(defun parse-literal (parser &optional message-value-p)
  "Step over the value of an option, and return it as a LITERAL.  A list is a
value only inside a message value."
  (let ((token (current-token parser)))
    (flet ((literal (kind value)
             (make-literal :kind kind :value value :token token)))
      (cond ((at-type-p parser :identifier)
             (literal :identifier (token-value (next-token parser))))
            ((at-type-p parser :string)
             (literal :string (parse-text parser "a string")))
            ((or (at-p parser #\{) (and message-value-p (at-p parser #\<)))
             (literal :message (parse-message-value parser)))
            ((and message-value-p (skip-p parser #\[))
             (literal :list
                      (unless (skip-p parser #\])
                        (let ((elements '()))
                          (parse-list parser #\]
                                      (lambda () (push (parse-literal parser t) elements)))
                          (nreverse elements)))))
            ((or (at-p parser #\-) (at-type-p parser :integer) (at-type-p parser :float))
             (parse-number parser))
            (t (fail-parsing parser "Expected a value."))))))

(defun parse-message-value (parser)
  "Step over a message value, in Google's text format between braces or angle
brackets.  Returns a list of ENTRY."
  (let ((close (if (char= (token-value (next-token parser)) #\{) #\} #\>)))
    (when (> (incf (parser-depth parser)) +default-max-depth+)
      (fail-parsing parser "This value is nested too deeply."))
    (prog1 (loop until (skip-p parser close)
                 collect (parse-entry parser)
                 do (or (skip-p parser #\,) (skip-p parser #\;)))
      (decf (parser-depth parser)))))

(defun parse-entry (parser)
  "Step over a field of a message value."
  (let* ((token (current-token parser))
         (name (if (skip-p parser #\[)
                   (prog1 (list (with-output-to-string (name)
                                  (write-string (parse-dotted-name parser "a name" nil) name)
                                  (when (skip-p parser #\/)
                                    (format name "/~A" (parse-dotted-name parser "a name" nil)))))
                     (expect-text parser #\]))
                   (parse-identifier parser "the name of a field"))))
    (unless (or (skip-p parser #\:) (at-p parser #\{) (at-p parser #\<))
      (fail-parsing parser "Expected \":\"."))
    (make-entry :name name :value (parse-literal parser t) :token token)))

(defun parse-option (parser descriptor)
  "Step over an option, NAME = VALUE, and add it to DESCRIPTOR.  The options
stay in reverse until the linker turns them round."
  (let ((token (current-token parser))
        (name (parse-option-name parser)))
    (expect-text parser #\=)
    (push (make-option :name name :literal (parse-literal parser) :token token)
          (descriptor-options descriptor))))

(defun parse-option-statement (parser descriptor)
  "Step over an option statement, and add the option to DESCRIPTOR."
  (expect-text parser "option")
  (parse-option parser descriptor)
  (expect-text parser #\;))

(defun parse-bracketed-options (parser descriptor)
  "Step over a list of options in brackets, if there is one, and add them to
DESCRIPTOR."
  (when (skip-p parser #\[)
    (parse-list parser #\] (lambda () (parse-option parser descriptor)))))

;;; Fields

(defun parse-label (parser)
  "Step over a label, if there is one, and return it."
  (let ((token (current-token parser)))
    (dolist (label '(("optional" . :optional) ("required" . :required) ("repeated" . :repeated)))
      (when (skip-p parser (car label))
        (when (and (editions-p parser) (not (eq (cdr label) :repeated)))
          (fail-at (parser-file parser) token
                   "Editions have no \"~A\".  Use features.field_presence instead." (car label)))
        (return (cdr label))))))

(defun parse-type (parser)
  "Step over a type.  Returns the scalar type or NIL, and the type's name."
  (let ((scalar (and (at-type-p parser :identifier)
                     (cdr (assoc (token-value (current-token parser)) *scalar-types*
                                 :test #'string=)))))
    (if scalar
        (values scalar (token-value (next-token parser)))
        (values nil (parse-dotted-name parser "the name of a type")))))

(defun parse-type-name (parser)
  "Step over the name of a message type and return it."
  (multiple-value-bind (scalar name) (parse-type parser)
    (when scalar
      (fail-parsing parser "\"~A\" is not a message type." name))
    name))

(defun camel-case (name)
  "NAME without its underscores, each letter after one and the first in upper case."
  (with-output-to-string (out)
    (let ((up t))
      (loop for char across name
            do (cond ((char= char #\_) (setf up t))
                     (t (write-char (if up (char-upcase char) char) out)
                        (setf up nil)))))))

(defun parse-map-field (parser field parent)
  "Step over the types of a map, and make the message type of its entries."
  (when (or (field-descriptor-label field) (field-descriptor-extendee-name field)
            (field-descriptor-oneof field))
    (fail-parsing parser "A map can't have a label, extend a message or belong to a oneof."))
  (expect-text parser #\<)
  (let ((entry (make-message-descriptor :file (parser-file parser) :parent parent
                                        :token (current-token parser) :map-entry-p t)))
    (flet ((add-field (name number)
             (let ((token (current-token parser)))
               (multiple-value-bind (type type-name) (parse-type parser)
                 (make-field-descriptor
                  :file (parser-file parser) :parent entry :token token
                  :name name :number number :label :optional :type type
                  :type-name (if type nil type-name) :type-token token)))))
      (let ((key (add-field "key" 1)))
        (expect-text parser #\,)
        (setf (message-descriptor-fields entry) (list key (add-field "value" 2)))))
    (expect-text parser #\>)
    (setf (field-descriptor-label field) :repeated
          (field-descriptor-type field) :message
          (field-descriptor-reference field) entry)
    entry))

(defun parse-field-options (parser field)
  "Step over the options of FIELD, among them default and json_name, which are
not options in descriptor.proto."
  (when (skip-p parser #\[)
    (parse-list parser #\]
                (lambda ()
                  (cond ((skip-p parser "default")
                         (when (field-descriptor-default-p field)
                           (fail-parsing parser "This field has a default already."))
                         (expect-text parser #\=)
                         (setf (field-descriptor-default field) (parse-literal parser)
                               (field-descriptor-default-p field) t))
                        ((skip-p parser "json_name")
                         (when (field-descriptor-json-name field)
                           (fail-parsing parser "This field has a json_name already."))
                         (expect-text parser #\=)
                         (setf (field-descriptor-json-name field)
                               (parse-characters parser "a string")))
                        (t (parse-option parser field)))))))

(defun parse-group-body (parser field token)
  "Step over the body of a group.  FIELD, whose name is at TOKEN, becomes a field
of the message type it declares, which is returned."
  (let ((name (descriptor-name field)))
    (when (editions-p parser)
      (fail-at (parser-file parser) token
               "Editions have no groups.  Use features.message_encoding = DELIMITED instead."))
    (unless (upper-case-p (char name 0))
      (fail-at (parser-file parser) token "The name of a group must start with a capital letter."))
    (setf (descriptor-name field) (string-downcase name))
    (parse-message-body parser (make-message-descriptor
                                :file (parser-file parser) :parent (descriptor-parent field)
                                :token token :name name
                                :comment (descriptor-comment field)))))

(defun before-angle-p (parser)
  "True if the token after the one PARSER is at, which isn't the last, is <."
  (let ((next (aref (parser-tokens parser) (1+ (parser-index parser)))))
    (and (eq (token-type next) :symbol) (char= (token-value next) #\<))))

(defun parse-field (parser parent &key oneof extendee-name extendee-token)
  "Step over a field.  Returns it, and the message type it declares if it is a
map or a group."
  (let* ((start (current-token parser))
         (label (parse-label parser))
         (type-token (current-token parser))
         (field (make-field-descriptor
                 :file (parser-file parser) :parent parent :comment (leading-comment start)
                 :label label :oneof oneof :type-token type-token
                 :extendee-name extendee-name :extendee-token extendee-token))
         (nested nil))
    (when (and label oneof)
      (fail-at (parser-file parser) start "A member of a oneof has no label."))
    ;; "map" and "group" may also be the names of types.
    (let ((map-p (and (at-p parser "map") (before-angle-p parser)))
          (group-p nil))
      (when map-p
        (next-token parser))
      (cond (map-p (setf nested (parse-map-field parser field parent)))
            (t
             (cond ((or label oneof))
                   ((= (file-syntax parser) +edition-proto2+)
                    (fail-at (parser-file parser) start
                             "Expected \"required\", \"optional\" or \"repeated\".")))
             (setf group-p (skip-p parser "group"))
             (unless group-p
               (multiple-value-bind (type type-name) (parse-type parser)
                 (setf (field-descriptor-type field) type
                       (field-descriptor-type-name field) (if type nil type-name))))
             (setf (field-descriptor-label field) (or label :optional)
                   (field-descriptor-optional-keyword-p field)
                   (and (eq label :optional) (= (file-syntax parser) +edition-proto3+)))))
      (let ((name-token (current-token parser)))
        (setf (descriptor-token field) name-token
              (descriptor-name field) (parse-identifier parser "the name of a field"))
        (expect-text parser #\=)
        (setf (field-descriptor-number-token field) (current-token parser)
              (field-descriptor-number field)
              (parse-integer-token parser 0 (1- (ash 1 31)) "a field number"))
        (parse-field-options parser field)
        (cond (group-p
               (setf nested (parse-group-body parser field name-token)
                     (field-descriptor-type field) :group
                     (field-descriptor-reference field) nested))
              (t (end-statement parser field)))
        (when map-p
          (setf (descriptor-name nested)
                (concatenate 'string (camel-case (descriptor-name field)) "Entry"))
          ;; The entry's fields inherit the features written for the map.
          (dolist (entry-field (message-descriptor-fields nested))
            (setf (descriptor-options entry-field)
                  (remove-if-not (lambda (option) (equal (first (option-name option)) "features"))
                                 (descriptor-options field)))))))
    (values field nested)))

;;; Ranges

(defun parse-ranges (parser descriptor minimum maximum)
  "Step over a list of ranges of numbers from MINIMUM to MAXIMUM."
  (loop collect (let* ((token (current-token parser))
                       (start (parse-integer-token parser minimum maximum "a number")))
                  (make-range-descriptor
                   :file (parser-file parser) :parent descriptor :token token :start start
                   :end (cond ((not (skip-p parser "to")) start)
                              ((skip-p parser "max") :max)
                              (t (parse-integer-token parser minimum maximum "a number")))))
        while (skip-p parser #\,)))

(defun parse-extension-ranges (parser message)
  "Step over an extensions statement of MESSAGE."
  (expect-text parser "extensions")
  (let ((ranges (parse-ranges parser message 0 (- (ash 1 31) 2))))
    (parse-bracketed-options parser (first ranges))
    (dolist (range (rest ranges))
      (setf (descriptor-options range) (descriptor-options (first ranges))))
    (expect-text parser #\;)
    (setf (message-descriptor-extension-ranges message)
          (revappend ranges (message-descriptor-extension-ranges message)))))

(defun parse-reserved (parser descriptor minimum maximum)
  "Step over a reserved statement.  Returns the ranges and the names it lists."
  (expect-text parser "reserved")
  (let ((ranges '()) (names '()))
    (cond ((at-type-p parser :string)
           (when (editions-p parser)
             (fail-parsing parser "In editions, reserved names are written without quotes."))
           (setf names (loop collect (parse-characters parser "a name")
                             while (skip-p parser #\,))))
          ((at-type-p parser :identifier)
           (unless (editions-p parser)
             (fail-parsing parser "Before editions, reserved names are written in quotes."))
           (setf names (loop collect (parse-identifier parser "a name")
                             while (skip-p parser #\,))))
          (t (setf ranges (parse-ranges parser descriptor minimum maximum))))
    (expect-text parser #\;)
    (values ranges names)))

;;; Enums

(defun parse-enum-value (parser enum)
  "Step over a value of ENUM and return it."
  (let* ((token (current-token parser))
         (value (make-enum-value-descriptor
                 :file (parser-file parser) :parent enum :token token
                 :comment (leading-comment token)
                 :name (parse-identifier parser "the name of an enum value"))))
    (expect-text parser #\=)
    (setf (enum-value-descriptor-number value)
          (parse-integer-token parser (- (ash 1 31)) (1- (ash 1 31)) "a number"))
    (parse-bracketed-options parser value)
    (end-statement parser value)
    value))

(defun parse-enum (parser parent visibility comment)
  "Step over an enum and return it."
  (expect-text parser "enum")
  (let* ((token (current-token parser))
         (enum (make-enum-descriptor
                :file (parser-file parser) :parent parent :token token :comment comment
                :visibility visibility :name (parse-identifier parser "the name of an enum"))))
    (parse-statements
     parser "enum"
     (lambda ()
       (cond ((at-p parser "option") (parse-option-statement parser enum))
             ((at-p parser "reserved")
              (multiple-value-bind (ranges names)
                  (parse-reserved parser enum (- (ash 1 31)) (1- (ash 1 31)))
                (setf (enum-descriptor-reserved-ranges enum)
                      (revappend ranges (enum-descriptor-reserved-ranges enum))
                      (enum-descriptor-reserved-names enum)
                      (revappend names (enum-descriptor-reserved-names enum)))))
             (t (push (parse-enum-value parser enum) (enum-descriptor-enum-values enum))))))
    (restore-order enum enum-descriptor-enum-values enum-descriptor-reserved-ranges
                   enum-descriptor-reserved-names)
    enum))

;;; Messages

(defun parse-visibility (parser)
  "Step over export or local before a message or an enum, from edition 2024 on.
Returns :EXPORT, :LOCAL or NIL."
  (when (> (file-syntax parser) 1000)
    (loop for (word . visibility) in '(("export" . :export) ("local" . :local))
          when (skip-p parser word)
            do (unless (or (at-p parser "message") (at-p parser "enum"))
                 (fail-parsing parser "\"~A\" goes only before a message or an enum." word))
               (return visibility))))

(defun parse-extend (parser parent add-extension add-message)
  "Step over an extend block.  Calls ADD-EXTENSION with each extension, and
ADD-MESSAGE with the message type of each group."
  (expect-text parser "extend")
  (let ((token (current-token parser))
        (name (parse-type-name parser))
        (empty-p t))
    (parse-block
     parser "extend block"
     (lambda ()
       (setf empty-p nil)
       (multiple-value-bind (field nested)
           (parse-field parser parent :extendee-name name :extendee-token token)
         (funcall add-extension field)
         (when nested
           (funcall add-message nested)))))
    (when empty-p
      (fail-at (parser-file parser) token "An extend block needs at least one field."))))

(defun parse-oneof (parser message)
  "Step over a oneof of MESSAGE."
  (let ((comment (leading-comment (expect-text parser "oneof")))
        (token (current-token parser))
        (others (message-descriptor-fields message)))
    (let ((oneof (make-oneof-descriptor
                  :file (parser-file parser) :parent message :token token :comment comment
                  :name (parse-identifier parser "the name of a oneof"))))
      (push oneof (message-descriptor-oneofs message))
      (parse-block
       parser "oneof"
       (lambda ()
         (if (at-p parser "option")
             (parse-option-statement parser oneof)
             (add-field parser message oneof))))
      (when (eq (message-descriptor-fields message) others)
        (fail-at (parser-file parser) token "A oneof needs at least one field.")))))

(defun add-field (parser message &optional oneof)
  "Step over a field and add it to MESSAGE, with the message type it declares."
  (multiple-value-bind (field nested) (parse-field parser message :oneof oneof)
    (push field (message-descriptor-fields message))
    (when nested
      (push nested (message-descriptor-messages message)))))

(defun parse-message-body (parser message)
  "Step over the body of MESSAGE, and return MESSAGE."
  (when (>= (incf (parser-depth parser)) +max-schema-depth+)
    (fail-parsing parser "Messages are nested too deeply."))
  (parse-statements
   parser "message"
   (lambda ()
     (let* ((comment (leading-comment (current-token parser)))
            (visibility (parse-visibility parser)))
       (cond ((at-p parser "message")
              (push (parse-message parser message visibility comment)
                    (message-descriptor-messages message)))
             ((at-p parser "enum")
              (push (parse-enum parser message visibility comment)
                    (message-descriptor-enums message)))
             ((at-p parser "extensions") (parse-extension-ranges parser message))
             ((at-p parser "reserved")
              (multiple-value-bind (ranges names)
                  (parse-reserved parser message 0 (- (ash 1 31) 2))
                (setf (message-descriptor-reserved-ranges message)
                      (revappend ranges (message-descriptor-reserved-ranges message))
                      (message-descriptor-reserved-names message)
                      (revappend names (message-descriptor-reserved-names message)))))
             ((at-p parser "extend")
              (parse-extend parser message
                            (lambda (field) (push field (message-descriptor-extensions message)))
                            (lambda (nested) (push nested (message-descriptor-messages message)))))
             ((at-p parser "option") (parse-option-statement parser message))
             ((at-p parser "oneof") (parse-oneof parser message))
             (t (add-field parser message))))))
  (decf (parser-depth parser))
  (restore-order message message-descriptor-fields message-descriptor-oneofs
                 message-descriptor-messages message-descriptor-enums
                 message-descriptor-extensions message-descriptor-extension-ranges
                 message-descriptor-reserved-ranges message-descriptor-reserved-names)
  message)

(defun parse-message (parser parent visibility comment)
  "Step over a message and return it."
  (expect-text parser "message")
  (let ((token (current-token parser)))
    (parse-message-body
     parser (make-message-descriptor
             :file (parser-file parser) :parent parent :token token :comment comment
             :visibility visibility :name (parse-identifier parser "the name of a message")))))

;;; Services

(defun parse-method (parser service)
  "Step over a method of SERVICE and return it."
  (let ((comment (leading-comment (expect-text parser "rpc")))
        (token (current-token parser)))
    (flet ((parse-side ()
             ;; Returns whether it streams, the type's name, and where that is.
             (expect-text parser #\()
             (let* ((stream-p (skip-p parser "stream"))
                    (token (current-token parser)))
               (multiple-value-prog1 (values stream-p (parse-type-name parser) token)
                 (expect-text parser #\))))))
      (let ((name (parse-identifier parser "the name of a method")))
        (multiple-value-bind (client-p input input-token) (parse-side)
          (expect-text parser "returns")
          (multiple-value-bind (server-p output output-token) (parse-side)
            (let ((method (make-method-descriptor
                           :file (parser-file parser) :parent service :token token
                           :comment comment :name name
                           :client-streaming-p client-p :input-name input
                           :input-token input-token
                           :server-streaming-p server-p :output-name output
                           :output-token output-token)))
              (if (at-p parser #\{)
                  (parse-statements parser "method"
                                    (lambda () (parse-option-statement parser method)))
                  (end-statement parser method))
              method)))))))

(defun parse-service (parser)
  "Step over a service and return it."
  (let ((comment (leading-comment (expect-text parser "service")))
        (token (current-token parser)))
    (let ((service (make-service-descriptor
                    :file (parser-file parser) :parent (parser-file parser) :token token
                    :comment comment :name (parse-identifier parser "the name of a service"))))
      (parse-statements
       parser "service"
       (lambda ()
         (if (at-p parser "option")
             (parse-option-statement parser service)
             (push (parse-method parser service) (service-descriptor-methods service)))))
      (restore-order service service-descriptor-methods)
      service)))

;;; Files

(defun parse-edition (parser)
  "Step over the syntax or edition statement, if there is one.  Returns the
edition as descriptor.proto numbers it."
  (flet ((parse-value ()
           (expect-text parser #\=)
           (let ((token (current-token parser)))
             (multiple-value-prog1 (values (parse-characters parser "a string") token)
               (expect-text parser #\;)))))
    (cond ((skip-p parser "syntax")
           (multiple-value-bind (syntax token) (parse-value)
             (cond ((string= syntax "proto2") +edition-proto2+)
                   ((string= syntax "proto3") +edition-proto3+)
                   (t (fail-at (parser-file parser) token
                               "Unknown syntax \"~A\".  Expected \"proto2\" or \"proto3\"."
                               syntax)))))
          ((skip-p parser "edition")
           (multiple-value-bind (edition token) (parse-value)
             (or (cdr (assoc edition *editions* :test #'string=))
                 (fail-at (parser-file parser) token
                          (if (member edition *later-editions* :test #'string=)
                              "Edition ~A is not supported yet."
                              "Unknown edition \"~A\".")
                          edition))))
          (t +edition-proto2+))))

(defun parse-import (parser)
  "Step over an import and return it."
  (expect-text parser "import")
  (let* ((kind (loop for (word . kind) in '(("public" . :public) ("weak" . :weak)
                                            ("option" . :option))
                     when (skip-p parser word)
                       return kind))
         (token (current-token parser))
         (new-p (> (file-syntax parser) 1000)))
    (when (and (eq kind :option) (not new-p))
      (fail-parsing parser "Before edition 2024, there is no \"import option\"."))
    (when (and (eq kind :weak) new-p)
      (fail-parsing parser "From edition 2024 on, there is no \"import weak\"."))
    (prog1 (make-import-declaration :kind kind :token token
                                    :name (parse-characters parser "the name of a file"))
      (expect-text parser #\;))))

(defun parse-package (parser)
  "Step over the package statement."
  (let ((file (parser-file parser)))
    (unless (string= (file-descriptor-package file) "")
      (fail-parsing parser "This file has a package already."))
    (expect-text parser "package")
    (setf (descriptor-token file) (current-token parser)
          (file-descriptor-package file)
          (parse-dotted-name parser "the name of a package" nil))
    (when (or (> (length (file-descriptor-package file)) +max-name-length+)
              (>= (count #\. (file-descriptor-package file)) +max-package-depth+))
      (fail-at file (descriptor-token file) "The name of this package is too long."))
    (expect-text parser #\;)))

(defun parse-file (octets name)
  "The FILE-DESCRIPTOR of the .proto file called NAME that holds OCTETS."
  (let* ((file (make-file-descriptor :name name))
         (parser (make-parser file (tokenize octets name))))
    (setf (file-descriptor-edition file) (parse-edition parser))
    (loop until (at-type-p parser :end)
          do (unless (skip-p parser #\;)
               (parse-top-level parser file)))
    (restore-order file file-descriptor-imports file-descriptor-messages file-descriptor-enums
                   file-descriptor-extensions file-descriptor-services)
    file))

(defun parse-top-level (parser file)
  "Step over one statement of FILE."
  (let* ((comment (leading-comment (current-token parser)))
         (visibility (parse-visibility parser)))
    (cond ((at-p parser "message")
           (push (parse-message parser file visibility comment) (file-descriptor-messages file)))
          ((at-p parser "enum")
           (push (parse-enum parser file visibility comment) (file-descriptor-enums file)))
          ((at-p parser "service")
           (push (parse-service parser) (file-descriptor-services file)))
          ((at-p parser "extend")
           (parse-extend parser file
                         (lambda (field) (push field (file-descriptor-extensions file)))
                         (lambda (nested) (push nested (file-descriptor-messages file)))))
          ((at-p parser "import")
           (push (parse-import parser) (file-descriptor-imports file)))
          ((at-p parser "package") (parse-package parser))
          ((at-p parser "option") (parse-option-statement parser file))
          (t (fail-parsing parser "Expected a message, enum, service, extend, import, package or option.")))))
